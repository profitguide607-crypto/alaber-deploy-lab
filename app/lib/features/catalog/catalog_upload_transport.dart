import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/repository_write_scope.dart';
import '../../core/networking/maintenance_network_gate.dart';
import '../../core/local_offline/local_offline_config.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import 'catalog_upload_session.dart';
import 'catalog_image_content.dart';

/// Capture before decoding or requesting a storage session. A successful API
/// response cannot rebind an older upload to a new endpoint, actor or workspace.
void Function() captureCatalogUploadGuard(
  Ref ref,
  String companyId, {
  String permission = 'catalog:write',
}) {
  final actor = ref.read(sessionProvider).asData?.value;
  final database = ref.read(localDatabaseProvider).asData?.value;
  final endpoint = ref.read(networkSettingsProvider).effectiveApiBaseUrl;
  final gate = ref.read(maintenanceNetworkGateProvider), fence = gate.context;
  void ensure() {
    final now = ref.read(sessionProvider).asData?.value;
    final settings = ref.read(networkSettingsProvider);
    if (localOfflineReview ||
        database == null ||
        database.isClosed ||
        !gate.accepts(fence) ||
        !settings.allowsNetwork ||
        settings.effectiveApiBaseUrl != endpoint ||
        !identical(database, ref.read(localDatabaseProvider).asData?.value) ||
        !identical(now, actor) ||
        now?.isActive != true ||
        now?.isGuest != false ||
        now?.mustChangePassword != false ||
        !now!.hasPermissionFor(companyId, permission) ||
        ref.read(selectedCompanyProvider) != companyId) {
      throw LocalWriteBlocked('catalog_upload_context_changed');
    }
  }

  ensure();
  return ensure;
}

/// A separate, credential-free client for storage PUT, not the authenticated
/// API Dio. The existing quarantine and repository scope are still mandatory.
Future<void> putCatalogUpload(
  Ref ref,
  String companyId,
  CatalogUploadSession session,
  Uint8List bytes,
  String mimeType, {
  String permission = 'catalog:write',
}) => runRepositoryWork(ref, () async {
  final actor = ref.read(sessionProvider).asData?.value;
  final company = ref.read(selectedCompanyProvider);
  final db = ref.read(localDatabaseProvider).asData?.value;
  final endpoint = ref.read(networkSettingsProvider).effectiveApiBaseUrl;
  final gate = ref.read(maintenanceNetworkGateProvider);
  final fence = gate.context;
  bool current() {
    try {
      final now = ref.read(sessionProvider).asData?.value;
      final settings = ref.read(networkSettingsProvider);
      return !localOfflineReview &&
          company == companyId &&
          db != null &&
          !db.isClosed &&
          settings.allowsNetwork &&
          settings.effectiveApiBaseUrl == endpoint &&
          gate.accepts(fence) &&
          identical(ref.read(localDatabaseProvider).asData?.value, db) &&
          identical(now, actor) &&
          now?.isActive == true &&
          now?.isGuest == false &&
          now?.mustChangePassword == false &&
          now!.hasPermissionFor(companyId, permission) &&
          ref.read(selectedCompanyProvider) == company;
    } catch (_) {
      return false;
    }
  }

  void ensureCurrent() {
    if (!current()) throw LocalWriteBlocked('catalog_upload_context_changed');
    session.assertUnexpired();
  }

  ensureCurrent();
  await verifyCatalogImageContent(bytes, mimeType);
  ensureCurrent();
  if (!catalogUploadMimeTypes.contains(mimeType) ||
      bytes.isEmpty ||
      bytes.length > catalogUploadMaxBytes) {
    throw const FormatException('invalid_catalog_upload_content');
  }
  final client = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 10),
      sendTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(seconds: 20),
      followRedirects: false,
      maxRedirects: 0,
    ),
  );
  client.interceptors.add(gate.interceptor());
  client.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        try {
          ensureCurrent();
          handler.next(options);
        } catch (_) {
          handler.reject(gate.cancelled(options));
        }
      },
    ),
  );
  final cancelToken = CancelToken();
  try {
    gate.registerTransfer(cancelToken);
    final response = await client.put<ResponseBody>(
      session.uploadUrl.toString(),
      data: bytes,
      cancelToken: cancelToken,
      options: Options(
        headers: {'Content-Type': mimeType},
        responseType: ResponseType.stream,
      ),
    );
    await response.data?.stream.listen((_) {}).cancel();
    ensureCurrent();
  } on DioException catch (error) {
    // Never expose requestOptions (signed URL/body) to UI, cache or outbox.
    if (!current() || error.type == DioExceptionType.cancel) {
      throw LocalWriteBlocked('catalog_upload_cancelled');
    }
    if (error.type == DioExceptionType.badCertificate ||
        error.response?.statusCode != null) {
      throw const CatalogUploadRejected();
    }
    throw const CatalogUploadUnavailable();
  } finally {
    client.close(force: true);
    gate.unregisterTransfer(cancelToken);
  }
});

/// Used by SyncRuntime through dependency injection; no raw Dio exists in sync.
Future<Map<String, dynamic>> uploadQueuedCatalogImage(
  Ref ref,
  String companyId,
  String productId,
  String fileName,
  String mimeType,
  Uint8List bytes,
) => runRepositoryWork(ref, () async {
  final ensureCurrent = captureCatalogUploadGuard(ref, companyId);
  await verifyCatalogImageContent(bytes, mimeType);
  ensureCurrent();
  final user = ref.read(sessionProvider).asData?.value;
  if (user == null ||
      !user.isActive ||
      user.isGuest ||
      user.mustChangePassword ||
      !user.hasPermissionFor(companyId, 'catalog:write')) {
    throw LocalWriteBlocked('catalogue_upload_permission_denied');
  }
  final row =
      (await ref
              .read(dioProvider)
              .post<Map<String, dynamic>>(
                '/catalog/companies/$companyId/products/$productId/images/upload-session',
                data: {
                  'fileName': fileName,
                  'mimeType': mimeType,
                  'byteSize': bytes.length,
                },
              )
              .whenComplete(ensureCurrent))
          .data ??
      {};
  ensureCurrent();
  final session = CatalogUploadSession.parse(
    row,
    companyId: companyId,
    productId: productId,
    mimeType: mimeType,
    byteSize: bytes.length,
  );
  await putCatalogUpload(ref, companyId, session, bytes, mimeType);
  return {
    'url': session.publicUrl.toString(),
    'storageKey': session.storageKey,
  };
});
