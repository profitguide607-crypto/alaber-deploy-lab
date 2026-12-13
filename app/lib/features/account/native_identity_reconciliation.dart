part of 'native_identity_import_service.dart';

class NativeIdentityReconcileUser {
  const NativeIdentityReconcileUser(this.id, this.name, this.login);
  final String id, name, login;
}

extension NativeIdentityReconcileSource on NativeIdentityImportReview {
  List<NativeIdentityReconcileUser> get identityUsers => List.unmodifiable(
    (jsonDecode(_payload['manifestJson'] as String)['users'] as List).map(
      (u) => NativeIdentityReconcileUser(
        u['id'] as String,
        u['displayName'] as String,
        u['loginIdentifier'] as String,
      ),
    ),
  );
}

class NativeIdentityReconcileReview {
  NativeIdentityReconcileReview._(
    this._parent,
    this._base,
    this._preview,
    this.changedUsers,
  );
  final NativeIdentityImportReview _parent;
  final String _base, _preview;
  final int changedUsers;
  List<Map<String, dynamic>> get deltas =>
      List<Map<String, dynamic>>.from(jsonDecode(_preview)['users'] as List);
  bool get isCurrent =>
      _parent.isCurrent &&
      DateTime.now().millisecondsSinceEpoch <
          (jsonDecode(_preview)['expires_at'] as int);
  Map<String, dynamic> get _command => {
    ...Map<String, dynamic>.from(jsonDecode(_base) as Map),
    'protocol': 'native-identity-reconcile-commit-v1',
    'preview': jsonDecode(_preview),
    'confirmed': true,
  };
}

extension NativeIdentityReconciliation on NativeIdentityImporter {
  Future<NativeIdentityReconcileReview> previewIdentityReconciliation(
    NativeIdentityImportReview parent,
    Set<int> selected,
  ) => _work(() async {
    _identityReconciliation = null;
    _definitionReconciliation = null;
    _accountKeyReview = null;
    _companyPolicyReview = null;
    _companySettingsReview = null;
    _reconciliation = null;
    if (!identical(_review, parent) || selected.isEmpty) {
      throw StateError('native_identity_fresh_selection_required');
    }
    await _reconcileCurrent(parent);
    final users =
        jsonDecode(parent._payload['manifestJson'] as String)['users'] as List;
    final targets = <String>[];
    for (final index in selected) {
      if (index < 0 || index >= users.length) {
        throw StateError('native_identity_target_unavailable');
      }
      targets.add(users[index]['id'] as String);
    }
    targets.sort();
    final challenge = List.generate(
      32,
      (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final base = {
      'protocol': 'native-identity-reconcile-preview-v1',
      'workspaceId': parent.workspaceId,
      'ownerId': parent.ownerId,
      'identity': parent._payload,
      'identityRequestHash': parent.requestHash,
      'targets': targets,
      'challenge': challenge,
    };
    final value = await ref
        .read(nativeHostProcessProvider)
        .importIdentity(base, assertCurrent: parent._assert);
    await _reconcileCurrent(parent);
    bool hex(dynamic v) => v is String && RegExp(r'^[a-f0-9]{64}$').hasMatch(v);
    if (value['protocol'] != base['protocol'] ||
        value['workspace_id'] != parent.workspaceId ||
        value['owner_user_id'] != parent.ownerId ||
        value['identity_request_hash'] != parent.requestHash ||
        value['challenge'] != challenge ||
        !hex(value['proof']) ||
        !hex(value['target_hash']) ||
        value['grants_permissions'] != false ||
        value['authority_activated'] != false ||
        value['business_data_imported'] != false ||
        value['phone_ownership_verified'] != false ||
        value['expires_at'] is! int ||
        (value['expires_at'] as int) <= DateTime.now().millisecondsSinceEpoch ||
        (value['expires_at'] as int) >
            DateTime.now().millisecondsSinceEpoch + 90000 ||
        value['users'] is! List ||
        (value['users'] as List).length != targets.length) {
      throw StateError('native_identity_reconcile_preview_invalid');
    }
    var changed = 0;
    for (var i = 0; i < targets.length; i++) {
      final row = (value['users'] as List)[i];
      final source = users.singleWhere((u) => u['id'] == targets[i]);
      final after = <String, dynamic>{
        'loginIdentifier': source['loginIdentifier'],
        'loginPhone': source['loginPhone'],
        'contactEmail': source['contactEmail'],
        'contactPhone': source['contactPhone'],
        'displayName': source['displayName'],
        'status': source['isActive'] != true
            ? 'suspended'
            : source['mustChangePassword'] == true
            ? 'pending'
            : 'active',
      };
      if (row is! Map ||
          row.keys.toSet().difference({
            'user_id',
            'fields',
            'credential_changed',
            'sessions_to_revoke',
          }).isNotEmpty ||
          row['user_id'] != targets[i] ||
          row['fields'] is! List ||
          row['credential_changed'] is! bool ||
          row['sessions_to_revoke'] is! int ||
          (row['sessions_to_revoke'] as int) < 0) {
        throw StateError('native_identity_reconcile_user_invalid');
      }
      final seen = <String>{};
      var last = -1;
      for (final delta in row['fields'] as List) {
        if (delta is! Map ||
            jsonEncode(delta.keys.toList()..sort()) !=
                jsonEncode(['after', 'before', 'field']) ||
            delta['field'] is! String ||
            !after.containsKey(delta['field']) ||
            !seen.add(delta['field'] as String) ||
            delta['after'] != after[delta['field']] ||
            delta['before'] == delta['after'] ||
            (delta['before'] != null && delta['before'] is! String) ||
            (delta['before'] is String &&
                (delta['before'] as String).length > 4096)) {
          throw StateError('native_identity_reconcile_delta_invalid');
        }
        final index = after.keys.toList().indexOf(delta['field'] as String);
        if (index <= last) {
          throw StateError('native_identity_reconcile_delta_invalid');
        }
        last = index;
      }
      if (seen.isNotEmpty || row['credential_changed'] == true) changed++;
    }
    if (value['changed_user_count'] != changed) {
      throw StateError('native_identity_reconcile_count_invalid');
    }
    final review = NativeIdentityReconcileReview._(
      parent,
      jsonEncode(base),
      jsonEncode(value),
      changed,
    );
    _identityReconciliation = review;
    return review;
  });

  Future<Map<String, dynamic>> confirmIdentityReconciliation(
    NativeIdentityReconcileReview review,
  ) => _work(() async {
    if (!identical(_identityReconciliation, review) ||
        !identical(_review, review._parent) ||
        !review.isCurrent ||
        review.changedUsers == 0) {
      throw StateError('native_identity_fresh_reconciliation_required');
    }
    _identityReconciliation = null;
    _definitionReconciliation = null;
    _accountKeyReview = null;
    _companyPolicyReview = null;
    _companySettingsReview = null;
    _reconciliation = null;
    _review = null;
    final parent = review._parent;
    await _reconcileCurrent(parent);
    final command = review._command;
    final result = await ref
        .read(nativeHostProcessProvider)
        .importIdentity(command, assertCurrent: parent._assert);
    await _reconcileCurrent(parent);
    final hash = sha256.convert(utf8.encode(jsonEncode(command))).toString();
    final preview = jsonDecode(review._preview);
    if (result['protocol'] != command['protocol'] ||
        result['workspace_id'] != parent.workspaceId ||
        result['owner_user_id'] != parent.ownerId ||
        result['identity_request_hash'] != parent.requestHash ||
        result['challenge'] != command['challenge'] ||
        result['command_hash'] != hash ||
        result['operation_id'] != 'native-identity-reconcile-$hash' ||
        result['target_hash'] != preview['target_hash'] ||
        result['changed_user_count'] != review.changedUsers ||
        jsonEncode(result['users']) != jsonEncode(preview['users']) ||
        result['identities_reconciled'] != true ||
        result['grants_permissions'] != false ||
        result['authority_activated'] != false ||
        result['business_data_imported'] != false ||
        result['phone_ownership_verified'] != false) {
      throw StateError('native_identity_reconcile_receipt_invalid');
    }
    return Map.unmodifiable(result);
  });
}
