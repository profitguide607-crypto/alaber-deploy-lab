part of 'native_identity_import_service.dart';

extension _NativePermissionCommands on NativeIdentityImporter {
  Future<Map<String, dynamic>> _confirmPermissions(
    NativeIdentityImportReview review,
  ) async {
    final plan = review.permissions!, definitions = review.definitions!;
    Future<void> current() async {
      review._assert();
      for (final entry in review._credentials.entries) {
        final value = await review._storage.readLocalCredential(entry.key);
        review._assert();
        if (value != entry.value) {
          throw StateError('native_identity_local_credential_changed');
        }
      }
    }

    await current();
    final result = await ref
        .read(nativeHostProcessProvider)
        .importIdentity(plan.command, assertCurrent: review._assert);
    await current();
    final catalogHash = sha256
        .convert(utf8.encode(jsonEncode(plan.command['catalog'])))
        .toString();
    if (result['protocol'] != 'native-permission-import-v1' ||
        result['workspace_id'] != review.workspaceId ||
        result['owner_user_id'] != review.ownerId ||
        result['operation_id'] != plan.command['operationId'] ||
        result['request_hash'] != plan.requestHash ||
        result['identity_request_hash'] != review.requestHash ||
        result['definition_manifest_hash'] != definitions.hash ||
        result['catalog_hash'] != catalogHash ||
        result['imported_scope_count'] != plan.scopeCount ||
        result['imported_permission_rows'] != plan.permissionRows ||
        result['permissions_imported'] != true ||
        result['grants_permissions'] != true ||
        result['business_data_imported'] != false ||
        result['authority_activated'] != false) {
      throw StateError('native_permission_receipt_invalid');
    }
    return Map<String, dynamic>.unmodifiable(result);
  }
}
