part of 'native_identity_import_service.dart';

class NativePermissionReconcileReview {
  NativePermissionReconcileReview._(
    this._parent,
    this._base,
    this._preview,
    this.restoredScopes,
    this.changedSource,
  );
  final NativeIdentityImportReview _parent;
  final String _base, _preview;
  final int restoredScopes;
  final bool changedSource;
  List<Map<String, dynamic>> get permissionDeltas =>
      List<Map<String, dynamic>>.from(jsonDecode(_preview)['scopes'] as List);
  bool get isCurrent =>
      _parent.isCurrent &&
      DateTime.now().millisecondsSinceEpoch <
          (jsonDecode(_preview)['expires_at'] as int);
  Set<int> get missingIndices {
    final rows = jsonDecode(_preview)['scopes'] as List;
    final scopes = _parent.permissions!.scopes;
    return {
      for (var i = 0; i < scopes.length; i++)
        if (rows.any(
          (r) =>
              r['user_id'] == scopes[i].userId &&
              r['company_id'] == scopes[i].companyId &&
              r['missing'] == true,
        ))
          i,
    };
  }

  Map<String, dynamic> get _command => {
    ...Map<String, dynamic>.from(jsonDecode(_base) as Map),
    'protocol': 'native-permission-reconcile-commit-v1',
    'preview': jsonDecode(_preview),
    'confirmed': true,
  };
}

extension NativePermissionReconciliation on NativeIdentityImporter {
  Future<void> _reconcileCurrent(NativeIdentityImportReview parent) async {
    parent._assert();
    for (final entry in parent._credentials.entries) {
      final value = await parent._storage.readLocalCredential(entry.key);
      parent._assert();
      if (value != entry.value) {
        throw StateError('native_identity_local_credential_changed');
      }
    }
  }

  Future<NativePermissionReconcileReview> previewPermissionReconciliation(
    NativeIdentityImportReview parent,
    Set<int> selected, {
    bool changedSource = false,
  }) => _work(() async {
    _reconciliation = null;
    _identityReconciliation = null;
    _definitionReconciliation = null;
    _accountKeyReview = null;
    _companyPolicyReview = null;
    _companySettingsReview = null;
    if (!identical(_review, parent) ||
        parent.permissions == null ||
        selected.isEmpty) {
      throw StateError('native_permission_fresh_selection_required');
    }
    await _reconcileCurrent(parent);
    final scopes = parent.permissions!.scopes;
    final targets = <Map<String, String>>[];
    for (final index in selected) {
      if (index < 0 ||
          index >= scopes.length ||
          !scopes[index].active ||
          scopes[index].passwordChange) {
        throw StateError('native_permission_target_unavailable');
      }
      targets.add({
        'userId': scopes[index].userId,
        'companyId': scopes[index].companyId,
      });
    }
    targets.sort(
      (a, b) => '${a['userId']}\u0000${a['companyId']}'.compareTo(
        '${b['userId']}\u0000${b['companyId']}',
      ),
    );
    final challenge = List.generate(
      32,
      (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final base = {
      'protocol': 'native-permission-reconcile-preview-v1',
      'workspaceId': parent.workspaceId,
      'ownerId': parent.ownerId,
      'identity': parent._payload,
      'identityRequestHash': parent.requestHash,
      'definitionManifestHash': parent.definitions!.hash,
      'sourcePermissionHash': parent.permissions!.requestHash,
      'targets': targets,
      'challenge': challenge,
      if (changedSource) 'policy': 'changed-source-permissions-v1',
      if (changedSource) 'definitionManifest': parent.definitions!.manifest,
    };
    final value = await ref
        .read(nativeHostProcessProvider)
        .importIdentity(base, assertCurrent: parent._assert);
    await _reconcileCurrent(parent);
    if (value['changed_source_policy'] != (changedSource ? true : null) ||
        value['protocol'] != base['protocol'] ||
        value['workspace_id'] != parent.workspaceId ||
        value['owner_user_id'] != parent.ownerId ||
        value['identity_request_hash'] != parent.requestHash ||
        value['definition_manifest_hash'] != parent.definitions!.hash ||
        value['source_permission_hash'] != parent.permissions!.requestHash ||
        value['challenge'] != challenge ||
        value['target_hash'] is! String ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(value['target_hash'] as String) ||
        value['proof'] is! String ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(value['proof'] as String) ||
        value['authority_activated'] != false ||
        value['business_data_imported'] != false ||
        value['expires_at'] is! int ||
        (value['expires_at'] as int) <= DateTime.now().millisecondsSinceEpoch ||
        (value['expires_at'] as int) >
            DateTime.now().millisecondsSinceEpoch + 90000 ||
        value['scopes'] is! List ||
        (value['scopes'] as List).length != targets.length) {
      throw StateError('native_permission_reconcile_preview_invalid');
    }
    var additions = 0;
    for (var i = 0; i < targets.length; i++) {
      final row = (value['scopes'] as List)[i], target = targets[i];
      final scope = scopes.singleWhere(
        (s) =>
            s.userId == target['userId'] && s.companyId == target['companyId'],
      );
      if (row is! Map ||
          row['user_id'] != target['userId'] ||
          row['company_id'] != target['companyId'] ||
          row['missing'] is! bool ||
          row['permission_count'] != scope.permissions.length) {
        throw StateError('native_permission_reconcile_scope_invalid');
      }
      if (changedSource) {
        List<String> codes(String key) {
          final raw = row[key];
          if (raw is! List ||
              raw.any(
                (p) => p is! String || !registeredPermissions.contains(p),
              )) {
            throw StateError('native_permission_policy_delta_invalid');
          }
          final list = List<String>.from(raw),
              sorted = List<String>.from(raw)..sort();
          if (list.toSet().length != list.length ||
              jsonEncode(list) != jsonEncode(sorted)) {
            throw StateError('native_permission_policy_delta_invalid');
          }
          return list;
        }

        final before = codes('permissions_before'),
            after = codes('permissions_after'),
            added = codes('added'),
            removed = codes('removed');
        if (jsonEncode(after) != jsonEncode(scope.permissions) ||
            jsonEncode(added) !=
                jsonEncode(after.where((p) => !before.contains(p)).toList()) ||
            jsonEncode(removed) !=
                jsonEncode(before.where((p) => !after.contains(p)).toList())) {
          throw StateError('native_permission_policy_delta_invalid');
        }
        if (jsonEncode(before) != jsonEncode(after)) additions++;
      } else if (row['missing'] == true) {
        additions++;
      }
    }
    if (value['restored_scope_count'] != additions) {
      throw StateError('native_permission_reconcile_count_invalid');
    }
    final review = NativePermissionReconcileReview._(
      parent,
      jsonEncode(base),
      jsonEncode(value),
      additions,
      changedSource,
    );
    _reconciliation = review;
    return review;
  });

  Future<Map<String, dynamic>> confirmPermissionReconciliation(
    NativePermissionReconcileReview review,
  ) => _work(() async {
    if (!identical(_reconciliation, review) ||
        !identical(_review, review._parent) ||
        !review.isCurrent ||
        review.restoredScopes == 0) {
      throw StateError('native_permission_fresh_reconciliation_required');
    }
    _reconciliation = null;
    _identityReconciliation = null;
    _definitionReconciliation = null;
    _accountKeyReview = null;
    _companyPolicyReview = null;
    _companySettingsReview = null;
    _review = null;
    final parent = review._parent;
    await _reconcileCurrent(parent);
    final command = review._command;
    final result = await ref
        .read(nativeHostProcessProvider)
        .importIdentity(command, assertCurrent: parent._assert);
    await _reconcileCurrent(parent);
    final hash = sha256.convert(utf8.encode(jsonEncode(command))).toString(),
        preview = jsonDecode(review._preview);
    if (result['changed_source_policy'] !=
            (review.changedSource ? true : null) ||
        result['protocol'] != command['protocol'] ||
        result['workspace_id'] != parent.workspaceId ||
        result['owner_user_id'] != parent.ownerId ||
        result['command_hash'] != hash ||
        result['operation_id'] != 'native-reconcile-$hash' ||
        result['source_permission_hash'] != parent.permissions!.requestHash ||
        result['target_hash'] != preview['target_hash'] ||
        result['restored_scope_count'] != review.restoredScopes ||
        jsonEncode(result['scopes']) != jsonEncode(preview['scopes']) ||
        result['permissions_reconciled'] != true ||
        result['grants_permissions'] != true ||
        result['authority_activated'] != false ||
        result['business_data_imported'] != false) {
      throw StateError('native_permission_reconcile_receipt_invalid');
    }
    return Map.unmodifiable(result);
  });
}
