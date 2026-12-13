part of 'workspace_scope_review.dart';

class _WorkspaceContext {
  const _WorkspaceContext(
    this.db,
    this.actor,
    this.authority,
    this.company,
    this.warehouse,
    this.device,
    this.companyName,
    this.warehouseName,
    this.current,
  );
  final LocalDatabase db;
  final SessionUser actor;
  final String authority,
      company,
      warehouse,
      device,
      companyName,
      warehouseName;
  final void Function() current;
}

/// An opaque one-use review. Callers cannot construct consent from text, IDs,
/// contact channels or a prior saved mapping. Not a session or authority grant.
class WorkspaceScopeReview {
  WorkspaceScopeReview._(
    this._context,
    this.localOwnerId,
    this._credentialId,
    this._verifierHash,
    this._current,
    this._remote,
  );
  final _WorkspaceContext _context;
  final String localOwnerId, _credentialId, _verifierHash;
  final void Function() _current;
  final _RemoteWorkspaceScope _remote;
  String get localCompanyId => _context.company;
  String get localWarehouseId => _context.warehouse;
  String get localCompanyName => _context.companyName;
  String get localWarehouseName => _context.warehouseName;
  String get remoteAccountId => _context.actor.id;
  String get remoteCompanyId => _remote.companyId;
  String get remoteWarehouseId => _remote.warehouseId;
  String get remoteCompanyName => _remote.companyName;
  String get remoteWarehouseName => _remote.warehouseName;
  String get authority => _context.authority;
  bool get isCurrent {
    try {
      _current();
      _remote.requireFresh();
      return true;
    } on StateError {
      return false;
    }
  }

  String get _key =>
      'workspace_scope_review_v1:${sha256.convert(utf8.encode(jsonEncode([_context.device, authority, localCompanyId, localWarehouseId])))}';
  Map<String, dynamic> get _mapping => {
    'schema': 1,
    'protocol': 'workspace-scope-review-v1',
    'local_owner_id': localOwnerId,
    'local_company_id': localCompanyId,
    'local_warehouse_id': localWarehouseId,
    'device_id': _context.device,
    'authority': authority,
    'authority_id': _remote.authorityId,
    'remote_account_id': remoteAccountId,
    'remote_company_id': remoteCompanyId,
    'remote_warehouse_id': remoteWarehouseId,
    'remote_revision': _remote.revision,
    'local_identity_fingerprint': sha256
        .convert(
          utf8.encode(
            jsonEncode([
              _context.db.entityRecord('session_user', localOwnerId),
              _context.db.entityRecord('company', localCompanyId),
              _context.db.entityRecord('warehouse', localWarehouseId),
            ]),
          ),
        )
        .toString(),
    'data_imported': false,
    'authority_activated': false,
    'grants_permissions': false,
  };
}

class _RemoteWorkspaceScope {
  const _RemoteWorkspaceScope(
    this.companyId,
    this.warehouseId,
    this.companyName,
    this.warehouseName,
    this.authorityId,
    this.revision,
    this.expiresAt,
  );
  final String companyId,
      warehouseId,
      companyName,
      warehouseName,
      authorityId,
      revision;
  final DateTime expiresAt;
  void requireFresh() {
    if (!expiresAt.isAfter(DateTime.now().toUtc())) {
      throw StateError('workspace_review_expired');
    }
  }

  factory _RemoteWorkspaceScope.parse(
    Map<String, dynamic>? value,
    String actor,
    String companyId,
    String warehouseId,
    String challenge,
  ) {
    final c = value?['company'], w = value?['warehouse'];
    bool digest(Object? v) =>
        v is String && RegExp(r'^[a-f0-9]{64}$').hasMatch(v);
    bool label(Object? v) =>
        v is String &&
        v.isNotEmpty &&
        v.length <= 240 &&
        !RegExp(r'[\x00-\x1f\x7f]').hasMatch(v);
    final checked = DateTime.tryParse('${value?['checked_at']}');
    final expires = DateTime.tryParse('${value?['expires_at']}');
    final now = DateTime.now().toUtc();
    if (value == null ||
        value['protocol'] != 'workspace-scope-review-v1' ||
        value['expected_owner_required'] != true ||
        value['owner_user_id'] != actor ||
        value['challenge'] != challenge ||
        !digest(value['authority_id']) ||
        !digest(value['revision']) ||
        value['grants_permissions'] != false ||
        value['data_imported'] != false ||
        value['authority_activated'] != false ||
        value['phone_ownership_verified'] != false ||
        c is! Map ||
        w is! Map ||
        c['id'] != companyId ||
        w['id'] != warehouseId ||
        w['company_id'] != companyId ||
        !label(c['name_ar']) ||
        !label(c['name_en']) ||
        !label(w['name_ar']) ||
        !label(w['name_en']) ||
        checked == null ||
        expires == null ||
        !checked.isUtc ||
        !expires.isUtc ||
        checked.isAfter(now.add(const Duration(seconds: 10))) ||
        checked.isBefore(now.subtract(const Duration(minutes: 2))) ||
        !expires.isAfter(now) ||
        !expires.isAfter(checked) ||
        expires.difference(checked) > const Duration(minutes: 2)) {
      throw const FormatException('workspace_review_server_contract_invalid');
    }
    return _RemoteWorkspaceScope(
      companyId,
      warehouseId,
      c['name_ar'] as String,
      w['name_ar'] as String,
      value['authority_id'] as String,
      value['revision'] as String,
      expires,
    );
  }
}
