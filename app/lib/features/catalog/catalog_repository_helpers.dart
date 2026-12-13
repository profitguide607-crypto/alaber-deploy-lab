part of 'catalog_repository.dart';

mixin _CatalogRepositoryHelpers {
  Ref get _ref;
  Future<LocalEntityStore> get _local;
  CatalogReadCache get _cache;
  Future<List<StoreCompany>> _refreshCompanies();
  Future<List<StoreWarehouse>> _refreshWarehouses(String companyId);

  List<Map<String, dynamic>> _rows(List<dynamic>? rows) => (rows ?? const [])
      .whereType<Map>()
      .map((row) => row.cast<String, dynamic>())
      .toList();

  bool _isLocalOnlyCompany(Map<String, dynamic> row) {
    final value = row['local_only'];
    return value == true ||
        value == 1 ||
        value?.toString().toLowerCase() == 'true';
  }

  String? _companyId(Map<String, dynamic> row) =>
      row['company_id']?.toString() ?? row['companyId']?.toString();

  bool _belongsToCompany(Map<String, dynamic> row, String? companyId) {
    if (companyId == null || companyId.isEmpty) return true;
    return _companyId(row) == companyId;
  }

  String _scopedEntityId(String type, Object? id, String? companyId) =>
      jsonEncode([type, companyId, id?.toString()]);

  String _categoryCacheKey(String? companyId) =>
      'catalog:categories:${jsonEncode([companyId])}';

  String _detailEntityId(String slug, String? companyId, String? warehouseId) =>
      jsonEncode(['detail', companyId, warehouseId, slug]);

  String _detailCacheKey(String slug, String? companyId, String? warehouseId) =>
      'catalog:detail:${jsonEncode([companyId, warehouseId, slug])}';

  String _productEntityId(
    Map<String, dynamic> row, {
    String? companyId,
    String? warehouseId,
  }) => jsonEncode([
    companyId ?? _companyId(row),
    warehouseId ??
        row['warehouse_id']?.toString() ??
        row['warehouseId']?.toString(),
    row['id']?.toString(),
  ]);

  Future<Map<String, dynamic>?> _localProductDetail(
    String slug, {
    String? companyId,
    String? warehouseId,
    bool markCached = false,
  }) async {
    final store = await _local;
    final candidates = <Map<String, dynamic>>[];
    final exact = store.get(
      'product_detail',
      _detailEntityId(slug, companyId, warehouseId),
    );
    final localCompany = companyId == null
        ? null
        : store.get('company', companyId);
    final localOnly = localCompany != null && _isLocalOnlyCompany(localCompany);
    // A remote/detail snapshot may be older than an edited local product.
    if (localOnly) {
      candidates.addAll(store.list('product'));
    } else {
      if (exact != null) candidates.add(exact);
      candidates
        ..addAll(store.list('product_detail'))
        ..addAll(store.list('product'));
    }
    for (final row in candidates) {
      final sameProduct =
          row['id']?.toString() == slug || row['slug']?.toString() == slug;
      final sameWarehouse =
          warehouseId == null ||
          row['warehouse_id']?.toString() == warehouseId ||
          row['warehouseId']?.toString() == warehouseId;
      final published = StorefrontQuery.published(row);
      if (!sameProduct ||
          !_belongsToCompany(row, companyId) ||
          !sameWarehouse ||
          !published) {
        continue;
      }
      final projected = localOnly
          ? LocalStorefrontProjection(store).product(row)
          : row;
      return markCached
          ? {...projected, '_cached': true, '_local_source': true}
          : projected;
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> _storefrontLocalRows([
    String? companyId,
    String? warehouseId,
  ]) async {
    final store = await _local;
    final projection = LocalStorefrontProjection(store);
    return store
        .list('product')
        .where(
          (row) =>
              _belongsToCompany(row, companyId) &&
              (warehouseId == null ||
                  (row['warehouse_id'] ?? row['warehouseId']) == warehouseId),
        )
        .map(projection.product)
        .toList();
  }

  bool _visibleLocalCompany(Map<String, dynamic> row) => catalogCompanyReadable(
    _ref.read(sessionProvider).asData?.value,
    row['id']?.toString(),
  );

  Future<Set<String>> _localOnlyCompanyIds() async => (await _local)
      .list('company')
      .where(_isLocalOnlyCompany)
      .map((row) => row['id']?.toString() ?? '')
      .where((id) => id.isNotEmpty)
      .toSet();

  Future<String?> _isLocalOnlyCompanyId(String? companyId) async {
    final id = companyId ?? _ref.read(selectedCompanyProvider);
    if (id == null || id.isEmpty) return null;
    final company = (await _local).get('company', id);
    return company != null &&
            _isLocalOnlyCompany(company) &&
            _visibleLocalCompany(company)
        ? id
        : null;
  }

  Future<String?> _localOnlySelectedCompanyId() async =>
      _isLocalOnlyCompanyId(_ref.read(selectedCompanyProvider));

  bool _belongsToSelectedCompany(Map<String, dynamic> row) {
    final companyId = _ref.read(selectedCompanyProvider);
    if (companyId == null || companyId.isEmpty) return false;
    return _belongsToCompany(row, companyId);
  }

  List<Map<String, dynamic>> _warehousesForCompany(
    List<Map<String, dynamic>> rows,
    String companyId,
  ) => rows.where((row) {
    final rowCompanyId =
        row['company_id']?.toString() ?? row['companyId']?.toString();
    return rowCompanyId == companyId;
  }).toList();

  List<Map<String, dynamic>> _filterLocalProducts(
    List<Map<String, dynamic>> rows, {
    String? companyId,
    String? warehouseId,
    String? query,
    String? category,
    String? brand,
    int? minPriceMinor,
    int? maxPriceMinor,
    bool inStockOnly = false,
    String sort = 'newest',
  }) {
    return StorefrontQuery.filter(
      rows,
      companyId: companyId,
      warehouseId: warehouseId,
      query: query,
      category: category,
      brand: brand,
      minPriceMinor: minPriceMinor,
      maxPriceMinor: maxPriceMinor,
      inStockOnly: inStockOnly,
      sort: sort,
    );
  }

  Future<List<StoreProduct>> _readLocalProductsFirst({
    String? companyId,
    String? warehouseId,
    String? query,
    String? category,
    String? brand,
    int? minPriceMinor,
    int? maxPriceMinor,
    required String sort,
    required bool inStockOnly,
    required int offset,
  }) async {
    final database = await _ref.read(localDatabaseProvider.future);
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
    final cached = await _cache.read(cacheKey);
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
    final cachedRows = cached?.value is List
        ? (cached!.value as List)
              .whereType<Map>()
              .map((row) => row.cast<String, dynamic>())
              .toList()
        : const <Map<String, dynamic>>[];
    final hasLocalRows = localRows.isNotEmpty;
    final result = await OfflineRepositorySupport(database)
        .readLocalFirst<List<StoreProduct>>(
          readLocal: () async {
            if (!hasLocalRows && cachedRows.isEmpty) return null;
            return LocalReadSnapshot<List<StoreProduct>>(
              value: hasLocalRows
                  ? localRows.map(StoreProduct.fromJson).toList()
                  : cachedRows
                        .map(
                          (row) => StoreProduct.fromJson(row, isCached: true),
                        )
                        .toList(),
              fetchedAt: cached?.fetchedAt,
              staleAfter: catalogCacheTtl,
              hasPendingWrites: localRows.any(
                (row) => database.hasOutstandingSyncOperation(
                  'product',
                  _productEntityId(
                    row,
                    companyId: companyId,
                    warehouseId: warehouseId,
                  ),
                ),
              ),
            );
          },
          refresh: () async => throw StateError(
            'The product read contract must not refresh in Offline mode',
          ),
          networkAllowed: false,
        );
    return result.value ?? const <StoreProduct>[];
  }

  String _productCacheKey(
    String? companyId,
    String? warehouseId,
    String? query,
    String? category,
    String? brand,
    int? minPriceMinor,
    int? maxPriceMinor,
    String sort,
    bool inStockOnly,
    int offset,
  ) {
    if (warehouseId == null &&
        brand == null &&
        minPriceMinor == null &&
        maxPriceMinor == null &&
        sort == 'newest' &&
        !inStockOnly) {
      return 'catalog:products:${jsonEncode([companyId, query, category, offset])}';
    }
    return 'catalog:products:${jsonEncode([companyId, warehouseId, query, category, brand, minPriceMinor, maxPriceMinor, sort, inStockOnly, offset])}';
  }

  bool _offlineError(DioException error) =>
      error.response == null || (error.response?.statusCode ?? 0) >= 500;
  Future<void> _refreshCompaniesQuiet() async {
    try {
      await _refreshCompanies();
    } catch (_) {}
  }

  Future<void> _refreshWarehousesQuiet(String companyId) async {
    try {
      await _refreshWarehouses(companyId);
    } catch (_) {}
  }
}
