import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/repository_write_scope.dart';
import '../../core/session/session_providers.dart';
import '../catalog/catalog_upload_session.dart';
import '../catalog/catalog_image_content.dart';
import '../catalog/catalog_upload_transport.dart';

/// Shares the single credential-free, maintenance-aware PUT transport with
/// catalog uploads; no signed URLs or failed uploads enter cache/outbox.
class CompanyMediaUploader {
  CompanyMediaUploader(this.ref);
  final Ref ref;
  Future<String> upload(
    String company,
    String purpose,
    String destination,
    Uint8List bytes,
    String mime,
    String fileName,
  ) => runRepositoryWork(ref, () async {
    final ensureCurrent = captureCatalogUploadGuard(
      ref,
      company,
      permission: 'companies:manage',
    );
    final identity = RegExp(r'^[A-Za-z0-9:_-]{1,120}$');
    if (!identity.hasMatch(company) ||
        !identity.hasMatch(destination) ||
        (purpose == 'logo' && destination != company) ||
        !{'logo', 'bank', 'wallet'}.contains(purpose)) {
      throw const FormatException('invalid_company_media_scope');
    }
    await verifyCatalogImageContent(bytes, mime);
    ensureCurrent();
    final row =
        (await ref
                .read(dioProvider)
                .post<Map<String, dynamic>>(
                  '/companies/$company/media/$purpose/upload-session',
                  data: {
                    'destinationId': destination,
                    'fileName': fileName,
                    'mimeType': mime,
                    'byteSize': bytes.length,
                  },
                )
                .whenComplete(ensureCurrent))
            .data;
    ensureCurrent();
    if (row == null) {
      throw const FormatException('invalid_company_media_session');
    }
    final session = CatalogUploadSession.parse(
      row,
      companyId: company,
      productId: destination,
      mimeType: mime,
      byteSize: bytes.length,
      scopePrefix: 'company-media/$company/$purpose/$destination/',
    );
    await putCatalogUpload(
      ref,
      company,
      session,
      bytes,
      mime,
      permission: 'companies:manage',
    );
    return session.publicUrl.toString();
  });
}

final companyMediaUploaderProvider = Provider(CompanyMediaUploader.new);
