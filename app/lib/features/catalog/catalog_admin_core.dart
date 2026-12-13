part of 'catalog_admin_repository.dart';

mixin _CatalogAdminCore {
  Ref get _ref;
  Map<String, dynamic> _scopeBody(
    String companyId,
    Map<String, dynamic> body, {
    String? productId,
  }) {
    _assertRowScope(companyId, body);
    if (productId != null &&
        [
          body['product_id'],
          body['productId'],
        ].any((v) => v != null && v != productId)) {
      throw const FormatException('catalogue_product_scope_mismatch');
    }
    return Map<String, dynamic>.from(body);
  }

  void _assertRowScope(String companyId, Map<String, dynamic> row) {
    if (companyId.isEmpty ||
        [
          row['company_id'],
          row['companyId'],
        ].any((v) => v != null && v != companyId)) {
      throw const FormatException('catalogue_company_scope_mismatch');
    }
  }

  String _remoteId(Map<String, dynamic> row) {
    final id = row['id'];
    if (id is! String || id.trim().isEmpty) {
      throw const FormatException('invalid_catalogue_response_id');
    }
    return id;
  }

  void _assertCachedProduct(String companyId, Map<String, dynamic> row) {
    final scope = row['company_id'] ?? row['companyId'];
    if (scope != companyId) {
      throw const FormatException('catalogue_cached_company_mismatch');
    }
  }

  Map<String, dynamic> _imageBody(
    String company,
    String product,
    Map<String, dynamic> body,
  ) {
    final clean = _scopeBody(company, body, productId: product);
    final url = clean['url'];
    if (url is! String) {
      throw const FormatException('invalid_catalogue_image_url');
    }
    if (url.startsWith('data:')) {
      if (url.length > 6 * 1024 * 1024) {
        throw const FormatException('catalogue_image_payload_too_large');
      }
      final comma = url.indexOf(',');
      final head = comma < 0 ? '' : url.substring(0, comma);
      final mime = switch (head) {
        'data:image/jpeg;base64' => 'image/jpeg',
        'data:image/png;base64' => 'image/png',
        'data:image/webp;base64' => 'image/webp',
        _ => throw const FormatException('unsupported_catalogue_image_data'),
      };
      final bytes = base64Decode(url.substring(comma + 1));
      validateCatalogImageBytes(bytes, mime);
      return {...clean, 'mimeType': mime, 'byteSize': bytes.length};
    }
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment) {
      throw const FormatException('invalid_catalogue_image_url');
    }
    return clean;
  }

  Future<OfflineRepositorySupport> get _offline async =>
      OfflineRepositorySupport(await _ref.read(localDatabaseProvider.future));
  Future<LocalEntityStore> get _local async =>
      LocalEntityStore(await _ref.read(localDatabaseProvider.future));
  bool _isOffline(DioException e) =>
      e.type != DioExceptionType.cancel &&
      e.type != DioExceptionType.badCertificate &&
      (e.response == null || (e.response?.statusCode ?? 0) >= 500);
  String _id(String prefix) =>
      '$prefix-${DateTime.now().toUtc().microsecondsSinceEpoch}';
  List<Map<String, dynamic>> _rows(Object? value) =>
      (value is List ? value : const [])
          .whereType<Map>()
          .map((e) => e.cast<String, dynamic>())
          .toList();

  Future<bool> _isLocalOnly(String companyId) async {
    final session = await _ref.read(sessionProvider.future);
    if (session?.isLocalOnly == true) {
      return true;
    }
    final company = (await _local).get('company', companyId);
    return company?['local_only'] == true;
  }

  Map<String, dynamic> _categoryPayload(
    String companyId,
    String id,
    Map<String, dynamic> body,
  ) {
    final nameAr = (body['name_ar'] ?? body['nameAr'] ?? '').toString();
    final nameEn = (body['name_en'] ?? body['nameEn'] ?? nameAr).toString();
    return {
      ...body,
      'id': id,
      'company_id': companyId,
      'local_only': true,
      'slug': (body['slug'] ?? id).toString(),
      'name_ar': nameAr,
      'name_en': nameEn,
    };
  }

  Map<String, dynamic>? _categoryFor(LocalEntityStore store, String? id) {
    if (id == null || id.isEmpty) return null;
    return store.get('category', id) ?? store.get('admin_category', id);
  }

  Map<String, dynamic> _variantPayload(
    String companyId,
    String productId,
    Map<String, dynamic> input,
  ) {
    final variantId = (input['id'] ?? _id('local-variant')).toString();
    final price = input['price_minor'] ?? input['priceMinor'];
    return {
      ...input,
      'id': variantId,
      'company_id': companyId,
      'product_id': productId,
      'local_only': true,
      if (input['item_kind'] == null && input['itemKind'] != null)
        'item_kind': input['itemKind'],
      if (price is num) ...{
        'price_minor': price.toInt(),
        'priceMinor': price.toInt(),
      },
    };
  }

  Map<String, dynamic> _productPayload(
    LocalEntityStore store,
    String companyId,
    String id,
    Map<String, dynamic> body, {
    Map<String, dynamic>? current,
  }) {
    if (current != null) _assertCachedProduct(companyId, current);
    final company = store.get('company', companyId);
    final functionalCurrency =
        (company?['functional_currency'] ?? company?['currency'])?.toString();
    final defaultWarehouse = store.list('warehouse').where((row) {
      final warehouseCompany =
          row['company_id']?.toString() ?? row['companyId']?.toString();
      final code = (row['code'] ?? '').toString().toUpperCase();
      return warehouseCompany == companyId && code == 'MAIN';
    }).firstOrNull;
    final warehouseId =
        body['warehouse_id'] ??
        body['warehouseId'] ??
        current?['warehouse_id'] ??
        current?['warehouseId'] ??
        defaultWarehouse?['id'];
    final categoryId =
        (body['category_id'] ??
                body['categoryId'] ??
                current?['category_id'] ??
                current?['categoryId'])
            ?.toString();
    final category = _categoryFor(store, categoryId);
    final inputVariants = body['variants'] is List
        ? (body['variants'] as List)
              .whereType<Map>()
              .map((row) => row.cast<String, dynamic>())
              .toList()
        : null;
    final variants = inputVariants == null
        ? ((current?['variants'] as List?) ?? const [])
              .whereType<Map>()
              .map((row) => row.cast<String, dynamic>())
              .toList()
        : [
            for (final variant in inputVariants)
              _variantPayload(companyId, id, variant),
          ];
    final firstVariant = variants
        .whereType<Map>()
        .firstOrNull
        ?.cast<String, dynamic>();
    final payload = <String, dynamic>{
      ...?current,
      ...body,
      'id': id,
      'company_id': companyId,
      'local_only': true,
      if (functionalCurrency != null && functionalCurrency.isNotEmpty) ...{
        'currency': functionalCurrency,
        'functional_currency': functionalCurrency,
      },
      'warehouse_id': ?warehouseId,
      'availability_known':
          body['availability_known'] ?? current?['availability_known'] ?? false,
      'status': body['status'] ?? current?['status'] ?? 'draft',
      'slug': (body['slug'] ?? current?['slug'] ?? id).toString(),
      'sku': (body['sku'] ?? current?['sku'] ?? '').toString(),
      'name_ar':
          (body['name_ar'] ??
                  body['nameAr'] ??
                  current?['name_ar'] ??
                  current?['nameAr'] ??
                  '')
              .toString(),
      'name_en':
          (body['name_en'] ??
                  body['nameEn'] ??
                  current?['name_en'] ??
                  current?['nameEn'] ??
                  '')
              .toString(),
      if (categoryId != null) ...{
        'category_id': categoryId,
        'category': categoryId,
      },
      if (category != null) ...{
        'category_name_ar': category['name_ar'],
        'category_name_en': category['name_en'],
      },
      'variants': variants,
    };
    final firstPrice =
        firstVariant?['price_minor'] ?? firstVariant?['priceMinor'];
    if (firstPrice is num) {
      payload['price_minor'] = firstPrice.toInt();
      payload['amount_minor'] = firstPrice.toInt();
    } else {
      payload.remove('price_minor');
      payload.remove('priceMinor');
      payload.remove('amount_minor');
      payload.remove('amountMinor');
    }
    if (firstVariant != null) {
      payload['variant_id'] = firstVariant['id'];
      payload['variant_sku'] = firstVariant['sku'];
      payload['variant_name'] = firstVariant['name'];
    }
    return payload;
  }

  void _putProduct(
    LocalEntityStore store,
    String companyId,
    Map<String, dynamic> product,
  ) {
    store.database.transaction(() {
      final id = product['id'].toString();
      store.put(type: 'product', id: id, payload: product);
      store.put(type: 'admin_product', id: '$companyId:$id', payload: product);
    });
  }
}
