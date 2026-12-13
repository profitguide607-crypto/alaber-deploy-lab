import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/database/repository_write_scope.dart';
import '../../core/local_offline/local_offline_config.dart';
import '../../core/networking/api_client.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../../core/session/session_storage.dart';
import '../auth/auth_repository.dart';

part 'workspace_scope_review_model.dart';

final workspaceScopeReviewProvider = Provider<WorkspaceScopeReviewer>(
  WorkspaceScopeReviewer.new,
);

/// Two independent proofs: the existing local owner's password and a current
/// server account authorized for the chosen remote company. This records an
/// explicit correspondence, NEVER imports data or enables sync/host authority.
class WorkspaceScopeReviewer {
  WorkspaceScopeReviewer(this.ref);
  final Ref ref;
  WorkspaceScopeReview? _review;
  Object? _attempt;
  bool _busy = false;

  Future<T> _work<T>(Future<T> Function(_WorkspaceContext) action) async {
    if (_busy) throw StateError('workspace_review_in_progress');
    _busy = true;
    try {
      return await runRepositoryWork(ref, () async {
        final db = await ref.read(localDatabaseProvider.future);
        final actor = ref.read(sessionProvider).asData?.value;
        final company = ref.read(selectedCompanyProvider);
        final warehouse = ref.read(selectedWarehouseProvider);
        final settings = ref.read(networkSettingsProvider);
        final authority = normalizeApiBaseUrl(settings.effectiveApiBaseUrl);
        if (db.isClosed ||
            db.isMaintenanceActive ||
            db.requiresRestoreReview ||
            localOfflineReview ||
            !settings.allowsNetwork ||
            authority == null ||
            actor == null ||
            actor.isGuest ||
            actor.isLocalOnly ||
            !actor.isActive ||
            actor.mustChangePassword ||
            company == null ||
            warehouse == null) {
          throw StateError('workspace_review_context_unavailable');
        }
        final uri = Uri.parse(authority);
        if (uri.scheme != 'https' &&
            !['localhost', '127.0.0.1', '::1'].contains(uri.host)) {
          throw StateError('workspace_review_secure_authority_required');
        }
        final companyRow = db.entityRecord('company', company);
        final warehouseRow = db.entityRecord('warehouse', warehouse);
        final store = LocalEntityStore(db);
        final c = store.get('company', company),
            w = store.get('warehouse', warehouse);
        bool active(Map<String, dynamic>? row) =>
            row != null && row['is_active'] != false && row['is_active'] != 0;
        if (!active(c) || !active(w) || w!['company_id'] != company) {
          throw StateError('workspace_review_local_scope_required');
        }
        final device = db.deviceId();
        final fence = db.networkFenceToken;
        final storage = ref.read(sessionStorageProvider);
        final auth = ref.read(localAuthServiceProvider);
        void current() {
          if (!ref.mounted ||
              db.isClosed ||
              db.isMaintenanceActive ||
              db.requiresRestoreReview ||
              !identical(db.networkFenceToken, fence) ||
              !identical(ref.read(localDatabaseProvider).asData?.value, db) ||
              !identical(ref.read(sessionProvider).asData?.value, actor) ||
              !identical(ref.read(networkSettingsProvider), settings) ||
              !identical(ref.read(sessionStorageProvider), storage) ||
              !identical(ref.read(localAuthServiceProvider), auth) ||
              ref.read(selectedCompanyProvider) != company ||
              ref.read(selectedWarehouseProvider) != warehouse ||
              db.syncMetadata('device_id') != device ||
              jsonEncode(db.entityRecord('company', company)) !=
                  jsonEncode(companyRow) ||
              jsonEncode(db.entityRecord('warehouse', warehouse)) !=
                  jsonEncode(warehouseRow)) {
            throw StateError('workspace_review_context_changed');
          }
        }

        current();
        return action(
          _WorkspaceContext(
            db,
            actor,
            authority,
            company,
            warehouse,
            device,
            c!['name_ar']?.toString() ?? c['name_en']?.toString() ?? company,
            w['name_ar']?.toString() ?? w['name_en']?.toString() ?? warehouse,
            current,
          ),
        );
      });
    } finally {
      _busy = false;
    }
  }

  Future<WorkspaceScopeReview> preview({
    required String localOwnerIdentifier,
    required String password,
    required String remoteCompanyId,
    required String remoteWarehouseId,
  }) {
    _review = null;
    final attempt = Object();
    _attempt = attempt;
    return _work((context) async {
      void current() {
        context.current();
        if (!identical(_attempt, attempt)) {
          throw StateError('workspace_review_superseded');
        }
      }

      current();
      final identifier = localOwnerIdentifier.trim().toLowerCase();
      if (identifier.isEmpty ||
          identifier.length > 254 ||
          password.isEmpty ||
          password.length > 256 ||
          !_scopeId(remoteCompanyId) ||
          !_scopeId(remoteWarehouseId)) {
        throw StateError('workspace_review_input_required');
      }
      final store = LocalEntityStore(context.db);
      // Contact phones/emails are not ownership proofs. Resolve ONE existing
      // unique local login alias, then verify its bound credential, never merge.
      final owners = store.list('session_user').where((row) {
        final user = SessionUser.fromJson(row);
        return user.isWorkspaceOwner &&
            user.isActive &&
            !user.mustChangePassword &&
            (row['login_identifier'] ?? row['email'])
                    ?.toString()
                    .trim()
                    .toLowerCase() ==
                identifier;
      }).toList();
      if (owners.length != 1) {
        throw StateError('workspace_review_owner_verification_required');
      }
      final owner = owners.single;
      final ownerId = owner['id'] as String;
      final ownerRecord = jsonEncode(
        context.db.entityRecord('session_user', ownerId),
      );
      final credentialId =
          owner['local_credential_id']?.toString() ?? identifier;
      if (credentialId.isEmpty) {
        throw StateError('workspace_review_owner_verification_required');
      }
      void ownerCurrent() {
        current();
        if (jsonEncode(context.db.entityRecord('session_user', ownerId)) !=
            ownerRecord) {
          throw StateError('workspace_review_local_owner_changed');
        }
      }

      final verifier = await ref
          .read(localAuthServiceProvider)
          .credentialForBinding(
            credentialId,
            password,
            isCurrent: () {
              ownerCurrent();
              return true;
            },
          );
      ownerCurrent();
      if (verifier == null) {
        throw StateError('workspace_review_owner_verification_required');
      }
      // The verifier/password never goes into the HTTP request, review, settings,
      // outbox, logging or UI result. Existing credentials remain unchanged.
      final remote = await _remote(
        context,
        remoteCompanyId,
        remoteWarehouseId,
        ownerCurrent,
      );
      ownerCurrent();
      final review = WorkspaceScopeReview._(
        context,
        ownerId,
        credentialId,
        sha256.convert(utf8.encode(verifier)).toString(),
        ownerCurrent,
        remote,
      );
      _review = review;
      return review;
    });
  }

  Future<_RemoteWorkspaceScope> _remote(
    _WorkspaceContext context,
    String company,
    String warehouse,
    void Function() current,
  ) async {
    current();
    final challenge = List.generate(
      32,
      (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final response = await ref
        .read(dioProvider)
        .get<Map<String, dynamic>>(
          '/auth/workspace-scope',
          queryParameters: {
            'expectedOwnerUserId': context.actor.id,
            'companyId': company,
            'warehouseId': warehouse,
            'challenge': challenge,
          },
          options: Options(
            followRedirects: false,
            headers: {'Cache-Control': 'no-store'},
            extra: {'credentialAuthority': context.authority},
          ),
        );
    current();
    return _RemoteWorkspaceScope.parse(
      response.data,
      context.actor.id,
      company,
      warehouse,
      challenge,
    );
  }

  Future<void> confirm(WorkspaceScopeReview review) => _work((context) async {
    if (!identical(_review, review)) {
      throw StateError('workspace_review_fresh_consent_required');
    }
    _review = null; // One consent; a failed confirmation requires a new review.
    review._current();
    context.current();
    final storage = ref.read(sessionStorageProvider);
    if (storage is! LocalCredentialStorage) {
      throw StateError('workspace_review_owner_verification_required');
    }
    final localStorage = storage as LocalCredentialStorage;
    final credential = await localStorage.readLocalCredential(
      review._credentialId,
    );
    review._current();
    if (credential == null ||
        sha256.convert(utf8.encode(credential)).toString() !=
            review._verifierHash) {
      throw StateError('workspace_review_local_credential_changed');
    }
    review._remote.requireFresh();
    final remote = await _remote(
      context,
      review.remoteCompanyId,
      review.remoteWarehouseId,
      review._current,
    );
    review._current();
    if (remote.revision != review._remote.revision ||
        remote.authorityId != review._remote.authorityId) {
      throw StateError('workspace_review_remote_scope_changed');
    }
    // Recheck after the network await as well: revoking/replacing a secure
    // credential during the server read must invalidate the local approval.
    final afterRemote = await localStorage.readLocalCredential(
      review._credentialId,
    );
    review._current();
    review._remote.requireFresh();
    remote.requireFresh();
    if (afterRemote != credential) {
      throw StateError('workspace_review_local_credential_changed');
    }
    final key = review._key;
    final encoded = jsonEncode(review._mapping);
    final existing = context.db.appSetting(key);
    if (existing != null && existing != encoded) {
      throw StateError('workspace_review_existing_mapping_requires_review');
    }
    // Synchronous, device-local append only through this adapter. No outbox or
    // business entity writes; no local_only flag, account ID or grant changed.
    if (existing == null) context.db.setAppSetting(key, encoded);
  });
}

bool _scopeId(String value) =>
    RegExp(r'^[A-Za-z0-9._:-]{1,80}$').hasMatch(value);
