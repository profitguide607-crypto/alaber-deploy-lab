import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/local_database.dart';
import '../../../core/database/local_entity_store.dart';
import '../../../core/routing/app_preferences.dart';
import '../../../core/session/session_providers.dart';
import '../../../features/auth/auth_repository.dart';
import '../domain/assistant_appearance.dart';

class AssistantAppearanceScope {
  const AssistantAppearanceScope(
    this.database,
    this.actor,
    this.company,
    this.authority,
    this.device,
  );
  final LocalDatabase database;
  final SessionUser actor;
  final String company, authority, device;
  String get key =>
      'assistant_ui_v1:${sha256.convert(utf8.encode(jsonEncode([actor.id, company, authority, device])))}';
}

final assistantAppearanceScopeProvider = Provider<AssistantAppearanceScope?>((
  ref,
) {
  final actor = ref.watch(sessionProvider).asData?.value;
  final company = ref.watch(selectedCompanyProvider);
  final db = ref.watch(localDatabaseProvider).asData?.value;
  final authority = ref.watch(networkSettingsProvider).effectiveApiBaseUrl;
  if (actor == null ||
      !actor.isActive ||
      actor.mustChangePassword ||
      company == null ||
      db == null ||
      db.isClosed) {
    return null;
  }
  var device = db.syncMetadata('device_id');
  if (device == null || device.isEmpty) {
    if (db.isMaintenanceActive || db.requiresRestoreReview) return null;
    // Reuse the existing canonical device metadata initializer, never the
    // visitor principal or a second assistant-specific device identity.
    device = db.deviceId();
  }
  return AssistantAppearanceScope(db, actor, company, authority, device);
});

final assistantAppearanceProvider =
    NotifierProvider<AssistantAppearanceController, AssistantAppearance>(
      AssistantAppearanceController.new,
    );

/// Synchronous private app_settings writes; no outbox, API, new table or history.
/// A captured scope is required so a late drag cannot save for the next user.
class AssistantAppearanceController extends Notifier<AssistantAppearance> {
  @override
  AssistantAppearance build() {
    final scope = ref.watch(assistantAppearanceScopeProvider);
    if (scope == null) return const AssistantAppearance();
    return AssistantAppearance.decode(scope.database.appSetting(scope.key));
  }

  bool saveFor(AssistantAppearanceScope? expected, AssistantAppearance next) {
    if (expected == null ||
        !identical(expected, ref.read(assistantAppearanceScopeProvider))) {
      return false;
    }
    final db = expected.database;
    if (db.isClosed || db.isMaintenanceActive || db.requiresRestoreReview) {
      return false;
    }
    final actor = ref.read(sessionProvider).asData?.value;
    if (!identical(actor, expected.actor) ||
        actor == null ||
        !actor.isActive ||
        actor.mustChangePassword ||
        ref.read(selectedCompanyProvider) != expected.company ||
        db.syncMetadata('device_id') != expected.device) {
      return false;
    }
    if (actor.isLocalOnly && !actor.isGuest) {
      // This metadata is a remember-me marker, not the live session authority.
      // An authenticated temporary session intentionally stores an empty value.
      // A missing marker or one belonging to a different account is rejected.
      final remembered = db.syncMetadata('local_session_user_id');
      final row = LocalEntityStore(db).get('session_user', actor.id);
      if (row == null ||
          jsonEncode(SessionUser.fromJson(row).toJson()) !=
              jsonEncode(actor.toJson()) ||
          (remembered != '' && remembered != actor.id)) {
        return false;
      }
    }
    // Validate even programmatic callers; corrupt or non-finite coordinates
    // must not be silently saved as a default preference.
    if (!next.x.isFinite ||
        !next.y.isFinite ||
        next.x < 0 ||
        next.x > 1 ||
        next.y < 0 ||
        next.y > 1) {
      return false;
    }
    try {
      db.setAppSetting(expected.key, next.encode());
      state = next;
      return true;
    } on StateError {
      return false;
    }
  }
}
