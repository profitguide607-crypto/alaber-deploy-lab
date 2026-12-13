import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/authorization/access_registry.dart';
import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/database/repository_write_scope.dart';
import '../../core/local_offline/local_offline_config.dart';
import '../../core/networking/native_host_provider.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../../core/session/session_storage.dart';
import '../auth/auth_repository.dart';
import 'native_definition_manifest.dart';
import 'native_permission_plan.dart';
import 'native_account_key_plan.dart';
import 'native_company_policy_snapshot.dart';
import 'native_company_settings_snapshot.dart';

part 'native_definition_commands.dart';
part 'native_definition_reconciliation.dart';
part 'native_permission_commands.dart';
part 'native_permission_reconciliation.dart';
part 'native_identity_reconciliation.dart';
part 'native_account_key_commands.dart';
part 'native_company_policy_commands.dart';
part 'native_company_settings_commands.dart';

final nativeIdentityImportProvider = Provider<NativeIdentityImporter>(
  NativeIdentityImporter.new,
);

/// Existing local session remains authoritative. The immutable server receipt
/// proves ID/credential transfer only, not role/domain migration or activation.
class NativeIdentityImportReview {
  NativeIdentityImportReview._(
    this._payload,
    this._credentials,
    this._current,
    this._storage,
    this.definitions,
    this.permissions,
  );
  final Map<String, dynamic> _payload;
  final Map<String, String> _credentials;
  final void Function() _current;
  final LocalCredentialStorage _storage;
  final NativeDefinitionTransfer? definitions;
  final NativePermissionTransfer? permissions;
  final DateTime _expires = DateTime.now().add(const Duration(minutes: 2));
  int get userCount =>
      (jsonDecode(_payload['manifestJson'] as String)['users'] as List).length;
  String get requestHash => _payload['requestHash'] as String;
  String get operationId => _payload['operationId'] as String;
  String get workspaceId =>
      jsonDecode(_payload['manifestJson'] as String)['workspaceId'] as String;
  String get ownerId =>
      jsonDecode(_payload['manifestJson'] as String)['ownerId'] as String;
  bool get isCurrent {
    try {
      _assert();
      return true;
    } catch (_) {
      return false;
    }
  }

  void _assert() {
    _current();
    if (!DateTime.now().isBefore(_expires)) {
      throw StateError('native_identity_review_expired');
    }
  }
}

class NativeIdentityImporter {
  NativeIdentityImporter(this.ref);
  final Ref ref;
  bool _busy = false;
  Object? _attempt;
  NativeIdentityImportReview? _review;
  NativePermissionReconcileReview? _reconciliation;
  NativeIdentityReconcileReview? _identityReconciliation;
  NativeDefinitionReconcileReview? _definitionReconciliation;
  NativeAccountKeyReview? _accountKeyReview;
  NativeCompanyPolicyReview? _companyPolicyReview;
  NativeCompanySettingsReview? _companySettingsReview;
  void discardReconciliationPreview() {
    _reconciliation = null;
    _identityReconciliation = null;
    _definitionReconciliation = null;
    _accountKeyReview = null;
    _companyPolicyReview = null;
    _companySettingsReview = null;
  }

  void cancelReview() {
    _reconciliation = null;
    _identityReconciliation = null;
    _definitionReconciliation = null;
    _accountKeyReview = null;
    _companyPolicyReview = null;
    _companySettingsReview = null;
    _review = null;
    _attempt = Object();
  }

  Future<T> _work<T>(Future<T> Function() action) async {
    if (_busy) throw StateError('native_identity_import_in_progress');
    _busy = true;
    try {
      return await runRepositoryWork(ref, action);
    } finally {
      _busy = false;
    }
  }

  Future<NativeIdentityImportReview> preview(
    String password, {
    NativeDefinitionMapping? definitionMapping,
    bool permissionsOnly = false,
  }) {
    _reconciliation = null;
    _identityReconciliation = null;
    _definitionReconciliation = null;
    _accountKeyReview = null;
    _companyPolicyReview = null;
    _companySettingsReview = null;
    _review = null;
    final attempt = Object();
    _attempt = attempt;
    return _work(() async {
      final db = await ref.read(localDatabaseProvider.future);
      final actor = ref.read(sessionProvider).asData?.value;
      final company = ref.read(selectedCompanyProvider),
          warehouse = ref.read(selectedWarehouseProvider);
      final settings = ref.read(networkSettingsProvider),
          storage = ref.read(sessionStorageProvider);
      if (localOfflineReview ||
          actor == null ||
          !actor.isWorkspaceOwner ||
          !actor.isActive ||
          actor.mustChangePassword ||
          db.isClosed ||
          db.isMaintenanceActive ||
          db.requiresRestoreReview ||
          !settings.allowsNetwork ||
          !settings.isMainServer ||
          settings.preferredLink != SyncLink.localServer ||
          storage is! LocalCredentialStorage ||
          password.isEmpty ||
          password.length > 256) {
        throw StateError('native_identity_owner_and_host_required');
      }
      final credentials = storage as LocalCredentialStorage;
      final store = LocalEntityStore(db);
      final owner = store.get('session_user', actor.id);
      if (owner == null) {
        throw StateError('native_identity_local_owner_required');
      }
      final persisted = SessionUser.fromJson(owner);
      if (!persisted.isWorkspaceOwner ||
          !persisted.isActive ||
          persisted.mustChangePassword) {
        throw StateError('native_identity_local_owner_required');
      }
      final snapshot = jsonEncode(db.entityRecords('session_user'));
      final definitionsSnapshot = definitionMapping == null
          ? null
          : nativeDefinitionSnapshot(store);
      final fence = db.networkFenceToken,
          auth = ref.read(localAuthServiceProvider);
      final process = ref.read(nativeHostProcessProvider);
      final device = db.deviceId();
      void current() {
        if (!ref.mounted ||
            !identical(_attempt, attempt) ||
            db.isClosed ||
            db.isMaintenanceActive ||
            db.requiresRestoreReview ||
            !identical(fence, db.networkFenceToken) ||
            !identical(ref.read(localDatabaseProvider).asData?.value, db) ||
            !identical(ref.read(sessionProvider).asData?.value, actor) ||
            !identical(ref.read(networkSettingsProvider), settings) ||
            !identical(ref.read(sessionStorageProvider), storage) ||
            !identical(ref.read(localAuthServiceProvider), auth) ||
            !identical(ref.read(nativeHostProcessProvider), process) ||
            ref.read(selectedCompanyProvider) != company ||
            ref.read(selectedWarehouseProvider) != warehouse ||
            db.syncMetadata('device_id') != device ||
            snapshot != jsonEncode(db.entityRecords('session_user')) ||
            (definitionsSnapshot != null &&
                definitionsSnapshot != nativeDefinitionSnapshot(store))) {
          throw StateError('native_identity_source_context_changed');
        }
      }

      current();
      String key(Map<String, dynamic> row) {
        final value =
            (row['local_credential_id'] ??
                    row['login_identifier'] ??
                    row['email'])
                ?.toString();
        if (value == null || value.isEmpty) {
          throw StateError('native_identity_missing_existing_credential');
        }
        return value;
      }

      final ownerCredential = await auth.credentialForBinding(
        key(owner),
        password,
        isCurrent: () {
          current();
          return true;
        },
      );
      current();
      if (ownerCredential == null) {
        throw StateError('native_identity_owner_password_required');
      }
      final status = await ref.read(nativeHostProvider.future);
      current();
      if (!status.running || !status.runtimeVerified || status.authorityReady) {
        throw StateError('native_identity_pinned_host_required');
      }
      final rows = store.list('session_user').where((row) {
        final user = SessionUser.fromJson(row);
        return user.isLocalOnly && !user.isGuest;
      }).toList()..sort((a, b) => '${a['id']}'.compareTo('${b['id']}'));
      if (rows.isEmpty || rows.length > 1000) {
        throw StateError('native_identity_transfer_batch_too_large');
      }
      final users = <Map<String, dynamic>>[], captured = <String, String>{};
      for (final row in rows) {
        current();
        for (final flag in ['is_active', 'must_change_password']) {
          if (row[flag] != null && row[flag] is! bool) {
            throw StateError('native_identity_legacy_flags_require_review');
          }
        }
        final user = SessionUser.fromJson(row);
        final credentialKey = key(row);
        final encoded = await credentials.readLocalCredential(credentialKey);
        current();
        if (encoded == null) {
          throw StateError('native_identity_missing_existing_credential');
        }
        if (user.id == actor.id && encoded != ownerCredential) {
          throw StateError('native_identity_local_credential_changed');
        }
        captured[credentialKey] = encoded;
        final identifier = (user.loginIdentifier ?? user.email)
            .trim()
            .toLowerCase();
        if (identifier.isEmpty || user.id.isEmpty) {
          throw StateError('native_identity_alias_review_required');
        }
        // Preserve the persisted scope sets, not SessionUser's derived owner
        // convenience permissions. No new permission is manufactured here.
        final rawScopes = row['companyRoles'] ?? const [];
        if (rawScopes is! List) {
          throw StateError('native_identity_scope_review_required');
        }
        final scopes = <Map<String, dynamic>>[];
        for (final scope in rawScopes) {
          if (scope is! Map ||
              scope['companyId'] is! String ||
              scope['roles'] is! List ||
              scope['permissions'] is! List) {
            throw StateError('native_identity_scope_review_required');
          }
          scopes.add({
            'companyId': scope['companyId'],
            'roles': List<String>.from(scope['roles'] as List)..sort(),
            'permissions': List<String>.from(scope['permissions'] as List)
              ..sort(),
          });
        }
        scopes.sort(
          (a, b) =>
              (a['companyId'] as String).compareTo(b['companyId'] as String),
        );
        users.add({
          'id': user.id,
          'loginIdentifier': identifier,
          'loginPhone': user.loginPhone,
          'contactEmail': user.email,
          'contactPhone': user.phone,
          'displayName': user.displayName ?? identifier,
          'isActive': user.isActive,
          'mustChangePassword': user.mustChangePassword,
          'isWorkspaceOwner': user.isWorkspaceOwner,
          'credential': encoded,
          'scopes': scopes,
        });
      }
      final workspace = sha256
          .convert(utf8.encode('${actor.id}\u0000$device'))
          .toString();
      final manifest = jsonEncode({
        'protocol': 'native-identity-import-v1',
        'workspaceId': workspace,
        'ownerId': actor.id,
        'deviceId': device,
        'users': users,
      });
      if (utf8.encode(manifest).length > 512 * 1024) {
        throw StateError('native_identity_transfer_batch_too_large');
      }
      final hash = sha256.convert(utf8.encode(manifest)).toString();
      final definitions = definitionMapping == null
          ? null
          : buildNativeDefinitions(
              store,
              definitionMapping,
              workspace: workspace,
              owner: actor.id,
              identityHash: hash,
            );
      if (permissionsOnly && definitions == null) {
        throw StateError('native_permission_definitions_required');
      }
      final permissions = permissionsOnly
          ? buildNativePermissions(
              Map<String, dynamic>.from(jsonDecode(manifest) as Map),
              definitions!,
            )
          : null;
      final review = NativeIdentityImportReview._(
        {
          'protocol': 'native-identity-import-v1',
          'manifestJson': manifest,
          'requestHash': hash,
          'operationId': 'native-identity-$hash',
          'confirmed': true,
        },
        captured,
        current,
        credentials,
        definitions,
        permissions,
      );
      review._assert();
      _review = review;
      return review;
    });
  }

  Future<Map<String, dynamic>> confirm(
    NativeIdentityImportReview review,
  ) => _work(() async {
    if (!identical(_review, review)) {
      throw StateError('native_identity_fresh_consent_required');
    }
    _review = null;
    review._assert();
    for (final entry in review._credentials.entries) {
      final encoded = await review._storage.readLocalCredential(entry.key);
      review._assert();
      if (encoded != entry.value) {
        throw StateError('native_identity_local_credential_changed');
      }
    }
    if (review.permissions != null) {
      return _confirmPermissions(review);
    }
    if (review.definitions != null) {
      return _confirmDefinitions(review);
    }
    final result = await ref
        .read(nativeHostProcessProvider)
        .importIdentity(review._payload, assertCurrent: review._assert);
    review._assert();
    for (final entry in review._credentials.entries) {
      final encoded = await review._storage.readLocalCredential(entry.key);
      review._assert();
      if (encoded != entry.value) {
        throw StateError('native_identity_local_credential_changed');
      }
    }
    if (result['protocol'] != 'native-identity-import-v1' ||
        result['workspace_id'] != review.workspaceId ||
        result['owner_user_id'] != review.ownerId ||
        result['operation_id'] != review.operationId ||
        result['request_hash'] != review.requestHash ||
        result['imported_users'] != review.userCount ||
        result['imported_contacts'] != review.userCount ||
        result['identity_imported'] != true ||
        result['grants_permissions'] != false ||
        result['business_data_imported'] != false ||
        result['authority_activated'] != false ||
        result['phone_ownership_verified'] != false) {
      throw StateError('native_identity_receipt_invalid');
    }
    // No session, network, local_only, review flag or outbox write. A lost reply
    // is recovered by re-verifying the unchanged source and the SAME hash/key.
    return Map<String, dynamic>.unmodifiable(result);
  });
}
