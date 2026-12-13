import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/authorization/visitor_identity.dart';
import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/database/repository_write_scope.dart';
import '../../core/local_offline/local_offline_config.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/guest_authority_binding.dart';
import '../../core/session/session_providers.dart';
import '../../core/session/session_storage.dart';
import '../../core/sync/guest_link_protocol.dart';

part 'guest_authority_link_commands.dart';

final guestAuthorityBridgeProvider = Provider<GuestAuthorityBridge>(
  GuestAuthorityBridge.new,
);

/// Adapts the existing guest transport and account link preview. It NEVER
/// migrates business rows, activates a local account or creates another session
/// engine. Creation/review are explicit; nothing runs on provider construction.
class GuestAuthorityBridge {
  GuestAuthorityBridge(this.ref);
  final Ref ref;
  bool _busy = false;
  GuestLinkReview? _review;
  Object? _previewAttempt;
  GuestLinkReview? get reviewedLink => _review;

  Future<T> _work<T>(
    bool guestOnly,
    Future<T> Function(
      GuestBindingScope,
      Dio,
      GuestCredentialStorage,
      void Function(),
    )
    action,
  ) async {
    if (_busy) throw StateError('guest_authority_in_progress');
    _busy = true;
    try {
      return await runRepositoryWork(ref, () async {
        final actor = ref.read(sessionProvider).asData?.value;
        final company = ref.read(selectedCompanyProvider);
        final warehouse = ref.read(selectedWarehouseProvider);
        final settings = ref.read(networkSettingsProvider);
        final db = await ref.read(localDatabaseProvider.future);
        final storage = ref.read(sessionStorageProvider);
        if (actor == null ||
            !actor.isActive ||
            actor.mustChangePassword ||
            actor.isGuest != guestOnly ||
            (!guestOnly && actor.isLocalOnly) ||
            company == null ||
            warehouse == null ||
            localOfflineReview ||
            !settings.allowsNetwork ||
            storage is! GuestCredentialStorage ||
            db.isMaintenanceActive ||
            db.requiresRestoreReview ||
            db.isClosed) {
          throw StateError('guest_authority_context_unavailable');
        }
        final local = LocalEntityStore(db);
        final companyRow = local.get('company', company);
        final warehouseRow = local.get('warehouse', warehouse);
        if (companyRow == null ||
            companyRow['local_only'] == true ||
            companyRow['is_active'] == false ||
            companyRow['is_active'] == 0 ||
            warehouseRow == null ||
            warehouseRow['company_id'] != company ||
            warehouseRow['is_active'] == false ||
            warehouseRow['is_active'] == 0) {
          throw StateError('guest_authority_remote_scope_required');
        }
        final scope = GuestBindingScope(
          authority: settings.effectiveApiBaseUrl,
          principalId: db.visitorPrincipalId(),
          companyId: company,
          warehouseId: warehouse,
        );
        final fence = db.networkFenceToken;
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
              ref.read(selectedCompanyProvider) != company ||
              ref.read(selectedWarehouseProvider) != warehouse ||
              db.visitorPrincipalId() != scope.principalId) {
            throw StateError('guest_authority_context_changed');
          }
          final companyNow = LocalEntityStore(db).get('company', company);
          final warehouseNow = LocalEntityStore(db).get('warehouse', warehouse);
          if (companyNow == null ||
              companyNow['local_only'] == true ||
              companyNow['is_active'] == false ||
              companyNow['is_active'] == 0 ||
              warehouseNow == null ||
              warehouseNow['company_id'] != company ||
              warehouseNow['is_active'] == false ||
              warehouseNow['is_active'] == 0) {
            throw StateError('guest_authority_remote_scope_required');
          }
          if (guestOnly) {
            final fresh = VisitorIdentity(LocalEntityStore(db)).session();
            if (fresh.id != actor.id ||
                !fresh.isActive ||
                !fresh.hasPermissionFor(company, 'orders:create')) {
              throw StateError('permission_denied');
            }
          }
        }

        current();
        return action(
          scope,
          ref.read(dioProvider),
          storage as GuestCredentialStorage,
          current,
        );
      });
    } finally {
      _busy = false;
    }
  }

  Options _options(GuestBindingScope scope, {String? token}) => Options(
    followRedirects: false,
    extra: {'credentialAuthority': scope.authority},
    headers: token == null ? const {} : {'x-guest-session': token},
  );

  Future<void> _validate(
    Dio dio,
    GuestAuthorityBinding binding,
    void Function() current,
  ) async {
    binding.requireUnexpired();
    current();
    final result = (await dio.get<Map<String, dynamic>>(
      '/guest/sessions',
      options: _options(binding.scope, token: binding.token),
    )).data;
    current();
    if (result == null ||
        result['guestSessionId'] != binding.serverGuestId ||
        result['companyId'] != binding.scope.companyId ||
        result['warehouseId'] != binding.scope.warehouseId ||
        result['expiresAt'] is! String ||
        DateTime.tryParse(result['expiresAt'] as String) != binding.expiresAt ||
        result['phone_ownership_verified'] != false ||
        result['grants_permissions'] != false) {
      throw const FormatException('guest_binding_server_validation_failed');
    }
  }

  /// Reuses the same credential on retry. Expired/revoked/corrupt credentials
  /// are retained and rejected, never silently rotated away from old history.
  Future<void> prepare() => _work(true, (scope, dio, storage, current) async {
    final existing = await storage.readGuestBinding(scope);
    current();
    if (existing != null) {
      await _validate(dio, existing, current);
      return;
    }
    final response = (await dio.post<Map<String, dynamic>>(
      '/guest/sessions',
      data: {'companyId': scope.companyId, 'warehouseId': scope.warehouseId},
      options: _options(scope),
    )).data;
    current();
    if (response == null) {
      throw const FormatException('guest_binding_ack_missing');
    }
    final binding = GuestAuthorityBinding.fromServer(response, scope);
    await _validate(dio, binding, current);
    current();
    await storage.writeGuestBinding(binding);
    // A late storage completion may retain the original scoped credential for
    // recovery, but can never publish success into a different actor/workspace.
    current();
  });

  /// Only the current server-authenticated account may preview the SAME guest
  /// proof. Confirmation queues a separate frozen command; preview never links.
  Future<Map<String, dynamic>> preview() {
    // Supersede old consent before ANY async/context/busy gate. Even a failed
    // re-review cannot leave an earlier consent available for a later mutation.
    _review = null;
    final attempt = Object();
    _previewAttempt = attempt;
    return _work(false, (scope, dio, storage, contextCurrent) async {
      void current() {
        contextCurrent();
        if (!identical(_previewAttempt, attempt)) {
          throw StateError('guest_link_preview_superseded');
        }
      }

      current();
      final binding = await storage.readGuestBinding(scope);
      current();
      if (binding == null) throw StateError('guest_binding_required');
      await _validate(dio, binding, current);
      final actor = ref.read(sessionProvider).asData!.value!;
      final profile = (await dio.get<Map<String, dynamic>>(
        '/auth/me',
        options: _options(scope),
      )).data;
      current();
      if (profile?['user'] is! Map ||
          profile!['user']['id'] != actor.id ||
          profile['user']['status'] != 'active') {
        throw StateError('guest_binding_verified_account_required');
      }
      final preview = (await dio.get<Map<String, dynamic>>(
        '/guest/link/preview',
        queryParameters: {
          'companyId': scope.companyId,
          'warehouseId': scope.warehouseId,
        },
        options: _options(scope, token: binding.token),
      )).data;
      current();
      if (preview == null ||
          preview['protocol'] != 'guest-account-link-v1' ||
          preview['guest_session_id'] != binding.serverGuestId ||
          preview['owner_user_id'] != actor.id ||
          preview['company_id'] != scope.companyId ||
          preview['warehouse_id'] != scope.warehouseId ||
          preview['phone_ownership_verified'] != false ||
          preview['grants_permissions'] != false ||
          !RegExp(r'^[a-f0-9]{64}$').hasMatch('${preview['cartRevision']}') ||
          !RegExp(r'^[a-f0-9]{64}$').hasMatch('${preview['guestRevision']}') ||
          ![
            preview['guest_item_count'],
            preview['guest_order_count'],
          ].every((v) => v is int && v >= 0)) {
        throw const FormatException('guest_link_preview_scope_invalid');
      }
      _review = GuestLinkReview._(
        Map<String, dynamic>.unmodifiable({
          'protocol': GuestLinkProtocol.protocol,
          'authority': scope.authority,
          'actorId': actor.id,
          'principalId': scope.principalId,
          'serverGuestId': binding.serverGuestId,
          'companyId': scope.companyId,
          'warehouseId': scope.warehouseId,
          'expectedCartRevision': preview['cartRevision'],
          'expectedGuestRevision': preview['guestRevision'],
          'expectedCartLines': preview['guest_item_count'],
          'expectedOrderCount': preview['guest_order_count'],
          'confirmed': true,
        }),
        current,
      );
      // Only non-sensitive summaries escape this adapter. The opaque review holds
      // frozen revisions, never a guest bearer or account credential.
      return {
        'guest_item_count': preview['guest_item_count'],
        'guest_order_count': preview['guest_order_count'],
        'linked': false,
        'phone_ownership_verified': false,
      };
    });
  }
}
