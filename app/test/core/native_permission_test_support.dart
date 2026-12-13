import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:app/features/account/native_identity_import_service.dart';

import 'native_definition_test_support.dart';
import 'workspace_scope_test_support.dart';

class NativePermissionFixture {
  final definitions = NativeDefinitionFixture();
  NativeIdentityImportReview? review;
  Future<void> initialize() async {
    await definitions.initialize();
    definitions.native.process.respond = (command, current) async =>
        receipt(command);
  }

  Future<NativeIdentityImportReview> preview() async {
    final value = await definitions.native.service.preview(
      scopePassword,
      definitionMapping: definitions.mapping,
      permissionsOnly: true,
    );
    review = value;
    return value;
  }

  Map<String, dynamic> receipt(Map<String, dynamic> c) => {
    'protocol': c['protocol'],
    'workspace_id': c['workspaceId'],
    'owner_user_id': c['ownerId'],
    'operation_id': c['operationId'],
    'request_hash': c['requestHash'],
    'identity_request_hash': c['identityRequestHash'],
    'definition_manifest_hash': c['definitionManifestHash'],
    'catalog_hash': sha256
        .convert(utf8.encode(jsonEncode(c['catalog'])))
        .toString(),
    'imported_scope_count': review?.permissions?.scopeCount ?? 1,
    'imported_permission_rows':
        review?.permissions?.permissionRows ?? (c['catalog'] as List).length,
    'permissions_imported': true,
    'grants_permissions': true,
    'business_data_imported': false,
    'authority_activated': false,
  };
  void close() => definitions.close();
}
