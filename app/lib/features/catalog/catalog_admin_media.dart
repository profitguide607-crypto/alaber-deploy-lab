part of 'catalog_admin_repository.dart';

mixin _CatalogAdminMedia
    on
        _CatalogAdminCore,
        _CatalogAdminOperations,
        _CatalogAdminImageProjection {
  Future<Map<String, dynamic>> _addImage(
    String companyId,
    String productId,
    Map<String, dynamic> body,
  ) async {
    if (await _isLocalOnly(companyId)) {
      final store = await _local;
      return store.database.transaction(() {
        final id = (body['id'] ?? _id('local-image')).toString();
        final existing = store
            .list('admin_image')
            .where(
              (row) => row['_scope']?.toString() == '$companyId:$productId',
            )
            .toList();
        final isPrimary =
            body['isPrimary'] == true ||
            body['is_primary'] == 1 ||
            existing.isEmpty;
        if (isPrimary) {
          for (final row in existing) {
            final oldId = row['id']?.toString();
            if (oldId == null) continue;
            store.put(
              type: 'admin_image',
              id: '$companyId:$productId:$oldId',
              payload: {...row, 'is_primary': 0, 'isPrimary': false},
            );
          }
        }
        final image = {
          ...body,
          'id': id,
          'company_id': companyId,
          'product_id': productId,
          '_scope': '$companyId:$productId',
          'alt_text': body['alt_text'] ?? body['altText'] ?? '',
          'sort_order':
              body['sort_order'] ?? body['sortOrder'] ?? existing.length,
          'is_primary': isPrimary ? 1 : 0,
          'isPrimary': isPrimary,
          'local_only': true,
        };
        store.put(
          type: 'admin_image',
          id: '$companyId:$productId:$id',
          payload: image,
        );
        _refreshLocalProductImages(store, companyId, productId);
        return image;
      });
    }
    return _write(
      '/catalog/companies/$companyId/products/$productId/images',
      'admin_image',
      '$companyId:$productId',
      {...body, 'companyId': companyId, 'productId': productId},
      'create',
    );
  }

  Future<Map<String, dynamic>> _uploadImage(
    String companyId,
    String productId,
    String path,
    String mimeType,
    Map<String, dynamic> metadata,
  ) async {
    final endpoint = _ref.read(networkSettingsProvider).effectiveApiBaseUrl;
    final file = XFile(path);
    if (!catalogUploadMimeTypes.contains(mimeType)) {
      throw const FormatException('Unsupported image MIME');
    }
    final length = await file.length();
    if (length <= 0 || length > catalogUploadMaxBytes) {
      throw const FormatException('Image exceeds local upload limit');
    }
    final bytes = await file.readAsBytes();
    await verifyCatalogImageContent(bytes, mimeType);
    if (!const {'image/jpeg', 'image/png', 'image/webp'}.contains(mimeType)) {
      throw const FormatException(
        'Only JPEG, PNG, and WebP images are supported',
      );
    }
    if (bytes.isEmpty || bytes.length > catalogUploadMaxBytes) {
      throw const FormatException(
        'Image exceeds the local backup-compatible limit',
      );
    }
    final clean = {...metadata}..remove('_localPath');
    if (await _isLocalOnly(companyId)) {
      return _addImage(companyId, productId, {
        ...clean,
        'url': 'data:$mimeType;base64,${base64Encode(bytes)}',
        'mimeType': mimeType,
        'byteSize': bytes.length,
      });
    }
    final ensureCurrent = captureCatalogUploadGuard(_ref, companyId);
    if (_ref.read(networkSettingsProvider).effectiveApiBaseUrl != endpoint) {
      throw LocalWriteBlocked('catalog_upload_context_changed');
    }
    try {
      final session =
          (await _ref
                  .read(dioProvider)
                  .post<Map<String, dynamic>>(
                    '/catalog/companies/$companyId/products/$productId/images/upload-session',
                    data: {
                      'fileName': file.name,
                      'mimeType': mimeType,
                      'byteSize': bytes.length,
                    },
                  )
                  .whenComplete(ensureCurrent))
              .data ??
          {};
      ensureCurrent();
      final validated = CatalogUploadSession.parse(
        session,
        companyId: companyId,
        productId: productId,
        mimeType: mimeType,
        byteSize: bytes.length,
      );
      await putCatalogUpload(_ref, companyId, validated, bytes, mimeType);
      return await _addImage(companyId, productId, {
        ...clean,
        'url': validated.publicUrl.toString(),
        'storageKey': validated.storageKey,
        'mimeType': mimeType,
        'byteSize': bytes.length,
      });
    } on CatalogUploadUnavailable {
      ensureCurrent();
      return _pendingUpload(
        companyId,
        productId,
        file.name,
        mimeType,
        bytes,
        clean,
      );
    } on DioException catch (error) {
      ensureCurrent();
      if (!_isOffline(error)) rethrow;
      return _pendingUpload(
        companyId,
        productId,
        file.name,
        mimeType,
        bytes,
        clean,
      );
    }
  }

  Future<Map<String, dynamic>> _pendingUpload(
    String companyId,
    String productId,
    String fileName,
    String mimeType,
    List<int> bytes,
    Map<String, dynamic> clean,
  ) async {
    final encoded = 'data:$mimeType;base64,${base64Encode(bytes)}';
    final id = _id('local-image');
    return (await _offline).pending(
      type: 'admin_image',
      id: '$companyId:$productId:$id',
      operation: 'create',
      payload: {
        ...clean,
        'id': id,
        '_scope': '$companyId:$productId',
        'company_id': companyId,
        'companyId': companyId,
        'product_id': productId,
        'productId': productId,
        'fileName': fileName,
        'url': encoded,
        'mimeType': mimeType,
        'byteSize': bytes.length,
        'local_pending': true,
      },
    );
  }

  Future<Map<String, dynamic>> _updateImage(
    String companyId,
    String productId,
    String imageId,
    Map<String, dynamic> body,
  ) async {
    if (await _isLocalOnly(companyId)) {
      final store = await _local;
      return store.database.transaction(() {
        final id = '$companyId:$productId:$imageId';
        final current =
            store.get('admin_image', id) ??
            {
              'id': imageId,
              'company_id': companyId,
              'product_id': productId,
              '_scope': '$companyId:$productId',
            };
        if (body['isPrimary'] == true || body['is_primary'] == 1) {
          for (final row
              in store
                  .list('admin_image')
                  .where(
                    (row) =>
                        row['_scope']?.toString() == '$companyId:$productId',
                  )) {
            final oldId = row['id']?.toString();
            if (oldId == null || oldId == imageId) continue;
            store.put(
              type: 'admin_image',
              id: '$companyId:$productId:$oldId',
              payload: {...row, 'is_primary': 0, 'isPrimary': false},
            );
          }
        }
        final updated = {
          ...current,
          ...body,
          'id': imageId,
          'alt_text':
              body['alt_text'] ?? body['altText'] ?? current['alt_text'] ?? '',
          'sort_order':
              body['sort_order'] ??
              body['sortOrder'] ??
              current['sort_order'] ??
              0,
          'is_primary': body['isPrimary'] == true || body['is_primary'] == 1
              ? 1
              : body['isPrimary'] == false || body['is_primary'] == 0
              ? 0
              : current['is_primary'] ?? 0,
          'local_only': true,
        };
        store.put(type: 'admin_image', id: id, payload: updated);
        _refreshLocalProductImages(store, companyId, productId);
        return updated;
      });
    }
    return _write(
      '/catalog/companies/$companyId/products/$productId/images/$imageId',
      'admin_image',
      '$companyId:$productId:$imageId',
      {
        ...body,
        'companyId': companyId,
        'productId': productId,
        'imageId': imageId,
      },
      'update',
      patch: true,
    );
  }

  Future<void> _removeImage(
    String companyId,
    String productId,
    String imageId,
  ) async {
    if (await _isLocalOnly(companyId)) {
      final store = await _local;
      store.database.transaction(() {
        store.database.deleteEntity(
          'admin_image',
          '$companyId:$productId:$imageId',
        );
        _refreshLocalProductImages(store, companyId, productId);
      });
      return;
    }
    try {
      await _ref
          .read(dioProvider)
          .delete<void>(
            '/catalog/companies/$companyId/products/$productId/images/$imageId',
          );
      (await _local).database.deleteEntity(
        'admin_image',
        '$companyId:$productId:$imageId',
      );
      return;
    } on DioException catch (e) {
      if (!_isOffline(e)) rethrow;
    }
    (await _offline).store.remove(
      'admin_image',
      '$companyId:$productId:$imageId',
      operationId: _id('delete-image'),
      payload: {
        'companyId': companyId,
        'productId': productId,
        'imageId': imageId,
      },
    );
  }
}
