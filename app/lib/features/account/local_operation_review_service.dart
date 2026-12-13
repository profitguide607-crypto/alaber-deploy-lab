import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/database/repository_write_scope.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../../core/sync/sync_providers.dart';
import '../auth/auth_repository.dart';

final localOperationReviewServiceProvider =
    Provider<LocalOperationReviewService>(
      (ref) => LocalOperationReviewService(ref),
    );

/// All decisions revalidate the same database, actor and company after dialog awaits.
class LocalOperationReviewService {
  LocalOperationReviewService(this.ref);
  final Ref ref;

  bool allowed(LocalDatabase db) {
    try {
      final user = ref.read(sessionProvider).asData?.value;
      if (user == null ||
          !user.isActive ||
          user.isGuest ||
          user.mustChangePassword ||
          db.isClosed ||
          db.isMaintenanceActive ||
          !identical(ref.read(localDatabaseProvider).asData?.value, db)) {
        return false;
      }
      if (user.isLocalOnly) {
        final row = LocalEntityStore(db).get('session_user', user.id);
        if (row == null) return false;
        final fresh = SessionUser.fromJson(row);
        return fresh.isWorkspaceOwner &&
            fresh.isActive &&
            !fresh.mustChangePassword;
      }
      final company = ref.read(selectedCompanyProvider);
      return company != null &&
          user.hasPermissionFor(company, 'companies:manage') &&
          user.hasPermissionFor(company, 'users:manage');
    } catch (_) {
      return false;
    }
  }

  Future<void> decide(
    LocalDatabase db,
    Map<String, Object?> row, {
    required SessionUser expectedActor,
    required String? expectedCompany,
    required String note,
    required bool retry,
  }) => runRepositoryWork(ref, () async {
    if (!identical(ref.read(sessionProvider).asData?.value, expectedActor) ||
        ref.read(selectedCompanyProvider) != expectedCompany ||
        !allowed(db)) {
      throw StateError('permission_denied');
    }
    if (retry) {
      final settings = ref.read(networkSettingsProvider);
      if (expectedActor.isLocalOnly ||
          !settings.allowsNetwork ||
          !settings.syncEnabled ||
          db.requiresRestoreReview) {
        throw StateError('recovery_quarantined');
      }
      db.authorizeCanonicalRetry(
        actor: expectedActor.id,
        id: row['id'] as String,
        expectedHash: row['hash'] as String,
        expectedStatus: row['status'] as String,
        note: note,
        company: expectedCompany,
      );
      await ref.read(syncRuntimeProvider).runOperation(row['id'] as String);
    } else {
      db.recordOperationReview(
        actor: expectedActor.id,
        id: row['id'] as String,
        expectedHash: row['hash'] as String,
        expectedStatus: row['status'] as String,
        note: note,
        company: expectedCompany,
        allOwners: expectedActor.isWorkspaceOwner,
      );
    }
  }, isAllowed: () => allowed(db));

  /// Receipt evidence is read-only and does not settle operations or lift quarantine.
  Future<Map<String, dynamic>> receipt(
    LocalDatabase db,
    Map<String, Object?> row,
  ) => runRepositoryWork(ref, () async {
    if (!allowed(db)) throw StateError('permission_denied');
    final user = ref.read(sessionProvider).asData!.value!;
    final settings = ref.read(networkSettingsProvider);
    if (user.isLocalOnly ||
        !settings.allowsNetwork ||
        db.requiresRestoreReview ||
        row['actor'] != user.id) {
      throw StateError('recovery_receipt_unavailable');
    }
    if (!const ['address', 'cart_line', 'order'].contains(row['entityType'])) {
      throw StateError('no_receipt_contract_for_entity');
    }
    final kind = row['entityType'] == 'address'
        ? 'address'
        : row['entityType'] == 'cart_line'
        ? 'cart'
        : 'checkout';
    final body =
        (await ref
                .read(dioProvider)
                .get<Map<String, dynamic>>(
                  '/commerce/recovery/$kind/${Uri.encodeComponent(row['id'] as String)}',
                ))
            .data;
    if (body == null ||
        body['actorId'] != user.id ||
        body['operationId'] != row['id']) {
      throw const FormatException('recovery_receipt_scope_mismatch');
    }
    return body;
  }, isAllowed: () => allowed(db));
}
