part of 'catalog_admin_repository.dart';

mixin _CatalogAdminOperations on _CatalogAdminCore {
  Map<String, dynamic> _createProductLocal(
    LocalEntityStore store,
    String companyId,
    Map<String, dynamic> body,
  ) {
    CatalogLocalIdentityGuard.verify(
      company: companyId,
      target: null,
      sku: body['sku'],
      slug: body['slug'],
      variantSkus: (body['variants'] as List).map((v) => v['sku'] as String),
      rows: [...store.list('admin_product'), ...store.list('product')],
    );
    final id = _id('local-product');
    if (store.get('product', id) != null ||
        store.get('admin_product', '$companyId:$id') != null) {
      throw StateError('catalogue_product_identity_collision');
    }
    final product = _productPayload(store, companyId, id, body);
    _putProduct(store, companyId, product);
    return product;
  }

  Future<List<dynamic>> _products(String companyId, {String query = ''}) async {
    final local = await _offline;
    final cached = local.store
        .list('admin_product')
        .where((r) => r['company_id']?.toString() == companyId)
        .toList();
    if (await _isLocalOnly(companyId)) return _filterProducts(cached, query);
    if (cached.isNotEmpty) {
      unawaited(_refreshProductsQuiet(companyId, query));
      return _filterProducts(cached, query);
    }
    return _refreshProducts(companyId, query);
  }

  Future<List<dynamic>> _refreshProducts(String companyId, String query) async {
    try {
      final result =
          (await _ref
                  .read(dioProvider)
                  .get<Map<String, dynamic>>(
                    '/catalog/companies/$companyId/products',
                    queryParameters: query.trim().isEmpty
                        ? null
                        : {'q': query.trim()},
                  ))
              .data?['items'] ??
          const [];
      final rows = _rows(result);
      for (final row in rows) {
        _assertRowScope(companyId, row);
        _remoteId(row);
      }
      final local = await _offline;
      local.database.transaction(() {
        for (final row in rows) {
          local.store.put(
            type: 'admin_product',
            id: '$companyId:${row['id']}',
            payload: {...row, 'company_id': companyId},
          );
        }
      });
      return rows;
    } on DioException catch (e) {
      if (!_isOffline(e)) rethrow;
      final rows = (await _offline).store
          .list('admin_product')
          .where((r) => r['company_id']?.toString() == companyId);
      return _filterProducts(rows.toList(), query);
    }
  }

  List<Map<String, dynamic>> _filterProducts(
    List<Map<String, dynamic>> rows,
    String query,
  ) {
    final text = query.trim().toLowerCase();
    if (text.isEmpty) return rows;
    return rows
        .where(
          (r) => r.values.any((v) => v.toString().toLowerCase().contains(text)),
        )
        .toList();
  }

  Future<void> _refreshProductsQuiet(String companyId, String query) async {
    try {
      await _refreshProducts(companyId, query);
    } catch (_) {}
  }

  Map<String, dynamic> _updateProductLocal(
    LocalEntityStore store,
    String companyId,
    String productId,
    Map<String, dynamic> body,
  ) {
    final current =
        store.get('admin_product', '$companyId:$productId') ??
        store.get('product', productId);
    if (current == null) throw StateError('product_not_found');
    _assertCachedProduct(companyId, current);
    CatalogLocalIdentityGuard.verify(
      company: companyId,
      target: productId,
      sku: body['sku'] ?? current['sku'],
      slug: body['slug'] ?? current['slug'],
      variantSkus: const [],
      rows: [...store.list('admin_product'), ...store.list('product')],
    );
    final product = _productPayload(
      store,
      companyId,
      productId,
      body,
      current: current,
    );
    _putProduct(store, companyId, product);
    return product;
  }

  Future<List<dynamic>> _drafts(String companyId) => _list(
    '/catalog/companies/$companyId/drafts',
    'admin_draft',
    companyId,
    companyId: companyId,
  );
  Future<List<dynamic>> _recipes(String companyId, {String? productId}) =>
      _list(
        '/catalog/companies/$companyId/recipes',
        'admin_recipe',
        companyId,
        companyId: companyId,
        query: productId == null ? null : {'productId': productId},
      );
  Future<List<dynamic>> _images(String companyId, String productId) => _list(
    '/catalog/companies/$companyId/products/$productId/images',
    'admin_image',
    '$companyId:$productId',
    companyId: companyId,
  );

  Future<List<dynamic>> _list(
    String path,
    String type,
    String scope, {
    required String companyId,
    Map<String, dynamic>? query,
  }) async {
    if (await _isLocalOnly(companyId)) {
      final store = await _local;
      if (type == 'admin_draft') {
        return store
            .list('admin_product')
            .where(
              (row) =>
                  row['company_id']?.toString() == scope &&
                  row['status'] == 'draft',
            )
            .toList();
      }
      return store
          .list(type)
          .where((row) => row['_scope']?.toString() == scope)
          .toList();
    }
    try {
      final response = await _ref
          .read(dioProvider)
          .get<Object?>(path, queryParameters: query);
      final rows = _rows(
        response.data is Map ? (response.data as Map)['items'] : response.data,
      );
      for (final row in rows) {
        _assertRowScope(companyId, row);
        _remoteId(row);
      }
      final local = await _offline;
      local.database.transaction(() {
        for (final row in rows) {
          final id = _remoteId(row);
          local.store.put(
            type: type,
            id: '$scope:$id',
            payload: {...row, '_scope': scope},
          );
        }
      });
      return rows;
    } on DioException catch (e) {
      if (!_isOffline(e)) rethrow;
      return (await _offline).store
          .list(type)
          .where((r) => r['_scope']?.toString() == scope)
          .toList();
    }
  }

  Future<Map<String, dynamic>> _write(
    String path,
    String type,
    String id,
    Map<String, dynamic> body,
    String operation, {
    bool patch = false,
  }) async {
    final wireBody = Map<String, dynamic>.from(body)
      ..remove('companyId')
      ..remove('company_id')
      ..remove('productId')
      ..remove('product_id')
      ..remove('imageId');
    try {
      final result =
          (patch
                  ? await _ref
                        .read(dioProvider)
                        .patch<Map<String, dynamic>>(path, data: wireBody)
                  : await _ref
                        .read(dioProvider)
                        .post<Map<String, dynamic>>(path, data: wireBody))
              .data ??
          {};
      _assertRowScope(
        body['companyId']?.toString() ?? body['company_id']?.toString() ?? '',
        result,
      );
      final imageCreate = type == 'admin_image' && operation == 'create';
      final cacheId = imageCreate ? '$id:${_remoteId(result)}' : id;
      if (type == 'admin_image' &&
          body['imageId'] != null &&
          result['id'] != body['imageId']) {
        throw const FormatException('catalogue_image_scope_mismatch');
      }
      (await _offline).store.put(
        type: type,
        id: cacheId,
        payload: {
          ...result,
          ...body,
          if (type == 'admin_image') ...{
            'id': result['id'],
            'company_id': body['companyId'],
            'product_id': body['productId'],
            '_scope': "${body['companyId']}:${body['productId']}",
          },
        },
      );
      return result;
    } on DioException catch (e) {
      if (!_isOffline(e)) rethrow;
      final imageCreate = type == 'admin_image' && operation == 'create';
      final pendingImageId = imageCreate ? _id('local-image') : null;
      final pendingId = imageCreate ? '$id:$pendingImageId' : id;
      return (await _offline).pending(
        type: type,
        id: pendingId,
        operation: operation,
        payload: {
          ...body,
          'id': pendingImageId ?? id,
          'local_pending': true,
          if (type == 'admin_image') ...{
            'company_id': body['companyId'],
            'product_id': body['productId'],
            '_scope': "${body['companyId']}:${body['productId']}",
          },
        },
      );
    }
  }
}
