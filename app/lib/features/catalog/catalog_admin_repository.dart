import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/database/offline_repository_support.dart';
import '../../core/database/repository_write_scope.dart';
import '../../core/session/session_providers.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/networking/api_client.dart';
import '../auth/auth_repository.dart';
import '../company/company_categories_repository.dart';
import 'catalog_category_acknowledgement.dart';
import 'catalog_product_request.dart';
import 'catalog_local_identity_guard.dart';
import 'catalog_product_acknowledgement.dart';
import 'catalog_upload_session.dart';
import 'catalog_image_content.dart';
import 'catalog_upload_transport.dart';
part 'catalog_admin_core.dart';
part 'catalog_admin_operations.dart';
part 'catalog_category_operations.dart';
part 'catalog_admin_image_projection.dart';
part 'catalog_admin_media.dart';
part 'catalog_admin_pricing.dart';
part 'catalog_product_commands.dart';

class CatalogAdminRepository
    with
        _CatalogAdminCore,
        _CatalogAdminOperations,
        _CatalogCategoryOperations,
        _CatalogAdminImageProjection,
        _CatalogAdminMedia,
        _CatalogAdminPricing,
        _CatalogProductCommands {
  CatalogAdminRepository(this._ref);
  @override
  final Ref _ref;

  bool _canManage(String companyId) {
    try {
      final user = _ref.read(sessionProvider).asData?.value;
      return companyId.isNotEmpty &&
          user?.isActive == true &&
          user?.isGuest == false &&
          user?.mustChangePassword == false &&
          user!.hasPermissionFor(companyId, 'catalog:write');
    } catch (_) {
      return false;
    }
  }

  Future<T> _scoped<T>(String companyId, Future<T> Function() work) {
    if (!_canManage(companyId)) throw StateError('permission_denied');
    return runRepositoryWork(
      _ref,
      work,
      isAllowed: () => _canManage(companyId),
    );
  }

  Future<Map<String, dynamic>> createCategory(
    String c,
    Map<String, dynamic> body,
  ) => _createCategory(c, body);
  Future<Map<String, dynamic>> createProduct(
    String c,
    Map<String, dynamic> body,
  ) => _productCommand(
    CatalogProductCommand.create,
    c,
    null,
    _scopeBody(c, body),
  );
  Future<List<dynamic>> products(String c, {String query = ''}) =>
      _scoped(c, () => _products(c, query: query));
  Future<Map<String, dynamic>> updateProduct(
    String c,
    String p,
    Map<String, dynamic> body,
  ) => _productCommand(
    CatalogProductCommand.update,
    c,
    p,
    _scopeBody(c, body, productId: p),
  );
  Future<List<dynamic>> drafts(String c) => _scoped(c, () => _drafts(c));
  Future<List<dynamic>> recipes(String c, {String? productId}) =>
      _scoped(c, () => _recipes(c, productId: productId));
  Future<List<dynamic>> images(String c, String p) =>
      _scoped(c, () => _images(c, p));
  Future<Map<String, dynamic>> addImage(
    String c,
    String p,
    Map<String, dynamic> body,
  ) => _scoped(c, () => _addImage(c, p, _imageBody(c, p, body)));
  Future<Map<String, dynamic>> uploadImage(
    String c,
    String p,
    String path,
    String mime,
    Map<String, dynamic> metadata,
  ) => _scoped(
    c,
    () => _uploadImage(c, p, path, mime, _scopeBody(c, metadata, productId: p)),
  );
  Future<Map<String, dynamic>> updateImage(
    String c,
    String p,
    String id,
    Map<String, dynamic> body,
  ) => _scoped(
    c,
    () => _updateImage(c, p, id, _scopeBody(c, body, productId: p)),
  );
  Future<Map<String, dynamic>> setPrice(String c, String v, int amount) =>
      _productCommand(CatalogProductCommand.price, c, v, {
        'amountMinor': amount,
      });
  Future<Map<String, dynamic>> publish(String c, String p) =>
      _productCommand(CatalogProductCommand.publish, c, p, {});
  Future<void> removeImage(String c, String p, String id) =>
      _scoped(c, () => _removeImage(c, p, id));
}

final catalogAdminRepositoryProvider = Provider<CatalogAdminRepository>(
  (ref) => CatalogAdminRepository(ref),
);
