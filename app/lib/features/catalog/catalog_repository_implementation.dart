part of 'catalog_repository.dart';

class _CatalogRepositoryImplementation with _CatalogRepositoryHelpers {
  _CatalogRepositoryImplementation(this._ref) : _cache = CatalogReadCache(_ref);

  @override
  final Ref _ref;
  @override
  final CatalogReadCache _cache;

  @override
  Future<LocalEntityStore> get _local async =>
      LocalEntityStore(await _ref.read(localDatabaseProvider.future));

  bool get _allowsNetwork =>
      !localOfflineReview && _ref.read(networkSettingsProvider).allowsNetwork;
  bool get _localIdentity =>
      _ref.read(sessionProvider).asData?.value?.isLocalOnly == true;

  Future<List<StoreCompany>> companies() async {
    final localRows = (await _local).list('company');
    if (_localIdentity) {
      return localRows
          .where((row) => _isLocalOnlyCompany(row) && _visibleLocalCompany(row))
          .map(StoreCompany.fromJson)
          .toList();
    }
    final actor = _ref.read(sessionProvider).asData?.value;
    final directory =
        actor != null && !actor.isGuest && actor.companyRoles.isNotEmpty;
    final cloudRows = localRows.where((row) {
      if (_isLocalOnlyCompany(row)) return false;
      if (actor == null || actor.isGuest) return true; // قبل الدخول: دليل الشركات المحلي كاملًا
      if (!directory) return row['_directory_actor'] == null;
      return actor.companyRoles.containsKey(row['id']) &&
          row['_directory_actor'] == actor.id;
    }).toList();
    if (cloudRows.isNotEmpty) {
      if (_allowsNetwork) unawaited(_refreshCompaniesQuiet());
      return cloudRows.map(StoreCompany.fromJson).toList();
    }
    if (!_allowsNetwork) return const [];
    return _refreshCompanies();
  }

  @override
  Future<List<StoreCompany>> _refreshCompanies() async {
    try {
      final actor = _ref.read(sessionProvider).asData?.value;
      final directory =
          actor != null && !actor.isGuest && actor.companyRoles.isNotEmpty;
      final response = await _ref
          .read(dioProvider)
          .get<List<dynamic>>(directory ? '/companies' : '/catalog/companies');
      final rows = _rows(response.data);
      final local = await _local;
      for (final row in rows) {
        local.put(
          type: 'company',
          id: row['id'].toString(),
          payload: {...row, if (directory) '_directory_actor': actor.id},
        );
      }
      return rows.map(StoreCompany.fromJson).toList();
    } on DioException catch (error) {
      if (!_offlineError(error)) rethrow;
      return (await _local)
          .list('company')
          .where((row) {
            final actor = _ref.read(sessionProvider).asData?.value;
            final directory =
                actor != null &&
                !actor.isGuest &&
                actor.companyRoles.isNotEmpty;
            return !_isLocalOnlyCompany(row) &&
                (directory
                    ? actor.companyRoles.containsKey(row['id']) &&
                          row['_directory_actor'] == actor.id
                    : row['_directory_actor'] == null);
          })
          .map(StoreCompany.fromJson)
          .toList();
    }
  }

  Future<List<CurrencyUnit>> currencies() async {
    final localRows = (await _local).list('currency');
    final companies = (await _local).list('company');
    final onlyLocalCompanies =
        companies.isNotEmpty && companies.every(_isLocalOnlyCompany);
    if (_localIdentity ||
        !_allowsNetwork ||
        onlyLocalCompanies ||
        await _localOnlySelectedCompanyId() != null) {
      return localRows.map(CurrencyUnit.fromJson).toList();
    }
    try {
      final response = await _ref
          .read(dioProvider)
          .get<List<dynamic>>('/currencies');
      final rows = _rows(response.data);
      final local = await _local;
      for (final row in rows) {
        local.put(type: 'currency', id: row['code'].toString(), payload: row);
      }
      return rows.map(CurrencyUnit.fromJson).toList();
    } on DioException catch (error) {
      if (!_offlineError(error)) rethrow;
      return (await _local)
          .list('currency')
          .map(CurrencyUnit.fromJson)
          .toList();
    }
  }

  Future<List<CatalogCategory>> categories() async {
    final localRows = (await _local).list('category');
    final selectedCompanyId = _ref.read(selectedCompanyProvider);
    if (_localIdentity) {
      final ids = await _localOnlyCompanyIds();
      return localRows
          .where(
            (row) =>
                ids.contains(_companyId(row)) &&
                _belongsToCompany(row, selectedCompanyId),
          )
          .map((row) => CatalogCategory.fromJson(row, isCached: true))
          .toList();
    }
    if (await _localOnlySelectedCompanyId() != null) {
      return localRows
          .where(_belongsToSelectedCompany)
          .map((row) => CatalogCategory.fromJson(row, isCached: true))
          .toList();
    }
    if (!_allowsNetwork) {
      return localRows
          .where((row) => _belongsToCompany(row, selectedCompanyId))
          .map((row) => CatalogCategory.fromJson(row, isCached: true))
          .toList();
    }
    try {
      final response = await _ref
          .read(dioProvider)
          .get<List<dynamic>>(
            '/catalog/categories',
            queryParameters: {'companyId': ?selectedCompanyId},
          );
      final rows = _rows(response.data)
          .where((row) => _belongsToCompany(row, selectedCompanyId))
          .toList();
      final local = await _local;
      for (final row in rows) {
        local.put(
          type: 'category',
          id: _scopedEntityId('category', row['id'], selectedCompanyId),
          payload: {...row, 'company_id': ?selectedCompanyId},
        );
      }
      await _cache.write(_categoryCacheKey(selectedCompanyId), [
        for (final row in rows) _cache.categoryRow(row),
      ]);
      return rows.map(CatalogCategory.fromJson).toList();
    } on DioException catch (error) {
      if (!_offlineError(error)) rethrow;
      final scopedRows = (await _local)
          .list('category')
          .where((row) => _belongsToCompany(row, selectedCompanyId))
          .toList();
      if (scopedRows.isNotEmpty) {
        return scopedRows
            .map((row) => CatalogCategory.fromJson(row, isCached: true))
            .toList();
      }
      final cached = await _cache.read(_categoryCacheKey(selectedCompanyId));
      if (cached?.value is! List) return const [];
      return (cached!.value as List)
          .whereType<Map>()
          .map(
            (row) => CatalogCategory.fromJson(
              row.cast<String, dynamic>(),
              isCached: true,
            ),
          )
          .toList();
    }
  }

  Future<List<StoreWarehouse>> warehouses(String companyId) async {
    if (companyId.isEmpty) return const [];
    if (_localIdentity && await _isLocalOnlyCompanyId(companyId) == null) {
      return const [];
    }
    final localRows = _warehousesForCompany(
      (await _local).list('warehouse'),
      companyId,
    );
    if (localRows.isNotEmpty) {
      if (await _isLocalOnlyCompanyId(companyId) == null && _allowsNetwork) {
        unawaited(_refreshWarehousesQuiet(companyId));
      }
      return localRows.map(StoreWarehouse.fromJson).toList();
    }
    if (await _isLocalOnlyCompanyId(companyId) != null) return const [];
    if (!_allowsNetwork) return const [];
    return _refreshWarehouses(companyId);
  }

  @override
  Future<List<StoreWarehouse>> _refreshWarehouses(String companyId) async {
    try {
      final response = await _ref
          .read(dioProvider)
          .get<List<dynamic>>('/catalog/companies/$companyId/warehouses');
      final rows = _rows(response.data);
      final local = await _local;
      for (final row in rows) {
        local.put(
          type: 'warehouse',
          id: row['id'].toString(),
          payload: {...row, 'company_id': companyId},
        );
      }
      return rows.map(StoreWarehouse.fromJson).toList();
    } on DioException catch (error) {
      if (!_offlineError(error)) rethrow;
      return _warehousesForCompany(
        (await _local).list('warehouse'),
        companyId,
      ).map(StoreWarehouse.fromJson).toList();
    }
  }

  Future<List<CatalogBrand>> brands() async {
    final localRows = (await _local).list('brand');
    final selectedCompanyId = _ref.read(selectedCompanyProvider);
    if (_localIdentity) {
      final ids = await _localOnlyCompanyIds();
      return localRows
          .where(
            (row) =>
                ids.contains(_companyId(row)) &&
                _belongsToCompany(row, selectedCompanyId),
          )
          .map(CatalogBrand.fromJson)
          .toList();
    }
    if (await _localOnlySelectedCompanyId() != null) {
      return localRows
          .where(_belongsToSelectedCompany)
          .map(CatalogBrand.fromJson)
          .toList();
    }
    if (!_allowsNetwork) {
      return localRows
          .where((row) => _belongsToCompany(row, selectedCompanyId))
          .map(CatalogBrand.fromJson)
          .toList();
    }
    try {
      final response = await _ref
          .read(dioProvider)
          .get<List<dynamic>>(
            '/catalog/brands',
            queryParameters: {'companyId': ?selectedCompanyId},
          );
      final rows = _rows(response.data)
          .where((row) => _belongsToCompany(row, selectedCompanyId))
          .toList();
      final local = await _local;
      for (final row in rows) {
        local.put(
          type: 'brand',
          id: _scopedEntityId('brand', row['slug'], selectedCompanyId),
          payload: {...row, 'company_id': ?selectedCompanyId},
        );
      }
      return rows.map(CatalogBrand.fromJson).toList();
    } on DioException catch (error) {
      if (!_offlineError(error)) rethrow;
      return (await _local)
          .list('brand')
          .where((row) => _belongsToCompany(row, selectedCompanyId))
          .map(CatalogBrand.fromJson)
          .toList();
    }
  }

  Future<List<StoreProduct>> products({
    String? companyId,
    String? warehouseId,
    String? query,
    String? category,
    String? brand,
    int? minPriceMinor,
    int? maxPriceMinor,
    String sort = 'newest',
    bool inStockOnly = false,
    int offset = 0,
  }) async {
    if (_localIdentity && companyId == null) return const [];
    final localOnlyCompanyId = await _isLocalOnlyCompanyId(companyId);
    if (_localIdentity && localOnlyCompanyId == null) return const [];
    if (localOnlyCompanyId != null) {
      final localRows = _filterLocalProducts(
        await _storefrontLocalRows(localOnlyCompanyId, warehouseId),
        companyId: localOnlyCompanyId,
        warehouseId: warehouseId,
        query: query,
        category: category,
        brand: brand,
        minPriceMinor: minPriceMinor,
        maxPriceMinor: maxPriceMinor,
        inStockOnly: inStockOnly,
        sort: sort,
      ).skip(offset).take(30).toList();
      return localRows.map(StoreProduct.fromJson).toList();
    }
    if (!_allowsNetwork) {
      return _readLocalProductsFirst(
        companyId: companyId,
        warehouseId: warehouseId,
        query: query,
        category: category,
        brand: brand,
        minPriceMinor: minPriceMinor,
        maxPriceMinor: maxPriceMinor,
        sort: sort,
        inStockOnly: inStockOnly,
        offset: offset,
      );
    }
    final cacheKey = _productCacheKey(
      companyId,
      warehouseId,
      query,
      category,
      brand,
      minPriceMinor,
      maxPriceMinor,
      sort,
      inStockOnly,
      offset,
    );
    try {
      final response = await _ref
          .read(dioProvider)
          .get<Map<String, dynamic>>(
            '/catalog/products',
            queryParameters: {
              'companyId': ?companyId,
              'warehouseId': ?warehouseId,
              if (query != null && query.isNotEmpty) 'q': query,
              'category': ?category,
              'brand': ?brand,
              'minPrice': ?minPriceMinor,
              'maxPrice': ?maxPriceMinor,
              'sort': sort,
              if (inStockOnly) 'inStockOnly': true,
              'limit': 30,
              'offset': offset,
            },
          );
      final items = (response.data ?? const {})['items'] as List? ?? const [];
      final rows = items
          .whereType<Map>()
          .map((row) => row.cast<String, dynamic>())
          .toList();
      final local = await _local;
      for (final row in rows) {
        local.put(
          type: 'product',
          id: _productEntityId(
            row,
            companyId: companyId,
            warehouseId: warehouseId,
          ),
          payload: {
            ...row,
            'company_id': ?companyId,
            'warehouse_id': ?warehouseId,
          },
        );
      }
      await _cache.write(cacheKey, [
        for (final row in rows) _cache.productRow(row),
      ]);
      return rows.map(StoreProduct.fromJson).toList();
    } on DioException catch (error) {
      if (!_offlineError(error)) rethrow;
      final localRows = _filterLocalProducts(
        await _storefrontLocalRows(companyId, warehouseId),
        companyId: companyId,
        warehouseId: warehouseId,
        query: query,
        category: category,
        brand: brand,
        minPriceMinor: minPriceMinor,
        maxPriceMinor: maxPriceMinor,
        inStockOnly: inStockOnly,
        sort: sort,
      ).skip(offset).take(30).toList();
      if (localRows.isNotEmpty) {
        return localRows.map(StoreProduct.fromJson).toList();
      }
      final cached = await _cache.read(cacheKey);
      if (cached?.value is! List) return const [];
      return (cached!.value as List)
          .whereType<Map>()
          .map(
            (row) => StoreProduct.fromJson(
              row.cast<String, dynamic>(),
              isCached: true,
            ),
          )
          .toList();
    }
  }

  Future<Map<String, dynamic>> product(
    String slug, {
    String? companyId,
    String? warehouseId,
  }) async {
    if (_localIdentity && companyId == null) return const {};
    final localOnlyCompanyId = await _isLocalOnlyCompanyId(companyId);
    if (_localIdentity && localOnlyCompanyId == null) return const {};
    if (localOnlyCompanyId != null) {
      return await _localProductDetail(
            slug,
            companyId: localOnlyCompanyId,
            warehouseId: warehouseId,
          ) ??
          const {};
    }
    if (!_allowsNetwork) {
      return await _localProductDetail(
            slug,
            companyId: companyId,
            warehouseId: warehouseId,
          ) ??
          const {};
    }
    try {
      final response = await _ref
          .read(dioProvider)
          .get<Map<String, dynamic>>(
            '/catalog/products/$slug',
            queryParameters: {
              'companyId': ?companyId,
              'warehouseId': ?warehouseId,
            },
          );
      final detail = response.data ?? const <String, dynamic>{};
      final local = await _local;
      if (detail['id'] != null) {
        local.put(
          type: 'product_detail',
          id: _detailEntityId(slug, companyId, warehouseId),
          payload: {
            ...detail,
            'company_id': ?companyId,
            'warehouse_id': ?warehouseId,
          },
        );
      }
      await _cache.write(
        _detailCacheKey(slug, companyId, warehouseId),
        _cache.productDetail(detail),
      );
      return detail;
    } on DioException catch (error) {
      if (!_offlineError(error)) rethrow;
      final local = await _localProductDetail(
        slug,
        companyId: companyId,
        warehouseId: warehouseId,
        markCached: true,
      );
      if (local != null) return local;
      final cached = await _cache.read(
        _detailCacheKey(slug, companyId, warehouseId),
      );
      if (cached?.value is! Map) return const {};
      return {
        ...(cached!.value as Map).cast<String, dynamic>(),
        '_cached': true,
      };
    }
  }
}
