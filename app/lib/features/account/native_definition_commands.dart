part of 'native_identity_import_service.dart';

extension _NativeDefinitionCommands on NativeIdentityImporter {
  Future<Map<String, dynamic>> _confirmDefinitions(
    NativeIdentityImportReview review,
  ) async {
    final transfer = review.definitions!;
    final process = ref.read(nativeHostProcessProvider);
    Future<void> credentialsCurrent() async {
      review._assert();
      for (final entry in review._credentials.entries) {
        final value = await review._storage.readLocalCredential(entry.key);
        review._assert();
        if (value != entry.value) {
          throw StateError('native_identity_local_credential_changed');
        }
      }
    }

    bool scoped(Map<String, dynamic> result, String protocol) =>
        result['protocol'] == protocol &&
        result['workspace_id'] == review.workspaceId &&
        result['owner_user_id'] == review.ownerId &&
        result['transfer_id'] == transfer.transferId &&
        result['manifest_hash'] == transfer.hash &&
        result['authority_activated'] == false;
    await credentialsCurrent();
    final status = await process.importIdentity({
      ...transfer.commit,
      'protocol': 'native-definition-status-v1',
    }, assertCurrent: review._assert);
    review._assert();
    if (!scoped(status, 'native-definition-status-v1') ||
        status['total_chunks'] != transfer.chunkCount ||
        status['received_indices'] is! List) {
      throw StateError('native_definition_status_invalid');
    }
    final indices = status['received_indices'] as List;
    if (indices.any((v) => v is! int || v < 0 || v >= transfer.chunkCount) ||
        indices.toSet().length != indices.length) {
      throw StateError('native_definition_status_invalid');
    }
    final staged = indices.toSet();
    for (var index = 0; index < transfer.chunkCount; index++) {
      if (staged.contains(index)) continue;
      await credentialsCurrent();
      final chunk = transfer.chunk(index);
      final ack = await process.importIdentity(
        chunk,
        assertCurrent: review._assert,
      );
      review._assert();
      if (!scoped(ack, 'native-definition-chunk-v1') ||
          ack['chunk_index'] != index ||
          ack['chunk_hash'] != chunk['chunkHash'] ||
          ack['staged'] != true ||
          ack['canonical_committed'] != false) {
        throw StateError('native_definition_chunk_ack_invalid');
      }
    }
    await credentialsCurrent();
    final result = await process.importIdentity(
      transfer.commit,
      assertCurrent: review._assert,
    );
    await credentialsCurrent();
    if (!scoped(result, 'native-definition-commit-v1') ||
        result['identity_request_hash'] != transfer.identityHash ||
        result['imported_companies'] != transfer.companies ||
        result['imported_accounts'] != transfer.accounts ||
        result['imported_warehouses'] != transfer.warehouses ||
        (transfer.costCenters > 0
            ? result['imported_cost_centers'] != transfer.costCenters
            : result.containsKey('imported_cost_centers') &&
                  result['imported_cost_centers'] != 0) ||
        result['imported_currency_support'] != transfer.currencySupport ||
        result['definitions_imported'] != true ||
        result['grants_permissions'] != false ||
        result['business_data_imported'] != false) {
      throw StateError('native_definition_commit_ack_invalid');
    }
    return Map.unmodifiable(result);
  }
}
