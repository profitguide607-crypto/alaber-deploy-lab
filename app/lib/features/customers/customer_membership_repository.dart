import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/database/repository_write_scope.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../auth/auth_repository.dart';
import 'customer_registration.dart';

final customerMembershipRepositoryProvider = Provider(
  CustomerMembershipRepository.new,
);
final customerDirectoryProvider = FutureProvider<List<Map<String, dynamic>>>((
  ref,
) async {
  ref.watch(sessionProvider);
  ref.watch(selectedCompanyProvider);
  ref.watch(localDatabaseProvider);
  return ref.read(customerMembershipRepositoryProvider).list();
});

/// Membership metadata only. Reuses verified account/customer IDs and existing
/// cash/credit types. Does NOT create identities, credit, discounts or receipts.
class CustomerMembershipRepository {
  CustomerMembershipRepository(this.ref);
  final Ref ref;
  SessionUser _actor(LocalEntityStore store, String company) {
    final session = ref.read(sessionProvider).asData?.value;
    if (session == null || !session.isLocalOnly || session.isGuest) {
      throw StateError('membership_local_contract_required');
    }
    final row = store.get('session_user', session.id);
    if (row == null) throw StateError('permission_denied');
    final actor = SessionUser.fromJson(row);
    if (!actor.isActive ||
        actor.mustChangePassword ||
        !actor.hasPermissionFor(company, 'users:manage') ||
        !actor.hasPermissionFor(company, 'screen:customers') ||
        !actor.hasPermissionFor(company, 'accounting:read') ||
        ref.read(selectedCompanyProvider) != company) {
      throw StateError('permission_denied');
    }
    return actor;
  }

  Future<List<Map<String, dynamic>>> list() async {
    final company = ref.read(selectedCompanyProvider);
    if (company == null) throw StateError('permission_denied');
    final db = await ref.read(localDatabaseProvider.future);
    final store = LocalEntityStore(db);
    _actor(store, company);
    return store
        .list('customer')
        .where((c) => c['company_id'] == company)
        .map(
          (c) => {
            ...c,
            'archival': store.getScoped(
              'customer_archival',
              company,
              '${c['id']}',
            ),
            'membership': store.getScoped(
              'customer_membership',
              company,
              '${c['id']}',
            ),
          },
        )
        .toList();
  }

  static bool eligibleOrder(
    Map<String, dynamic> row,
    String company,
    String customer,
  ) =>
      row['company_id'] == company &&
      row['customer_id'] == customer &&
      [
        'approved',
        'confirmed',
        'preparing',
        'processing',
        'shipped',
        'delivered',
      ].contains(row['status']);

  Future<void> archive(String customerId, bool archived) async {
    final company = ref.read(selectedCompanyProvider);
    if (company == null) throw StateError('permission_denied');
    final db = await ref.read(localDatabaseProvider.future);
    await runRepositoryWork(ref, () async {
      if (!identical(ref.read(localDatabaseProvider).asData?.value, db)) {
        throw StateError('membership_context_changed');
      }
      final store = LocalEntityStore(db),
          actor = _actor(LocalEntityStore(db), company);
      final customer = store.get('customer', customerId);
      if (customer == null || customer['company_id'] != company) {
        throw StateError('customer_scope_mismatch');
      }
      final before = store.getScoped('customer_archival', company, customerId);
      if (before?['archived'] == archived) return;
      db.transaction(() {
        final now = DateTime.now().toUtc().toIso8601String();
        final row = {
          'company_id': company,
          'customer_id': customerId,
          'archived': archived,
          'updated_at': now,
          'updated_by': actor.id,
        };
        store.put(
          type: 'customer_archival',
          scope: company,
          id: customerId,
          payload: row,
        );
        store.put(
          type: 'audit_event',
          scope: company,
          id: 'customer-archive:$customerId:$now',
          payload: {
            ...row,
            'action': archived ? 'customer.archived' : 'customer.unarchived',
            'before': before,
          },
        );
      });
    });
    ref.invalidate(customerDirectoryProvider);
  }

  Future<void> save(
    String customerId, {
    required CustomerKind kind,
    required bool archived,
    required bool active,
  }) async {
    final company = ref.read(selectedCompanyProvider);
    if (company == null) throw StateError('permission_denied');
    final db = await ref.read(localDatabaseProvider.future);
    await runRepositoryWork(ref, () async {
      if (!identical(ref.read(localDatabaseProvider).asData?.value, db)) {
        throw StateError('membership_context_changed');
      }
      final store = LocalEntityStore(db);
      final actor = _actor(store, company);
      final customer = store.get('customer', customerId);
      if (customer == null || customer['company_id'] != company) {
        throw StateError('customer_scope_mismatch');
      }
      final account = '${customer['owner_account_id'] ?? ''}';
      final principalRow = store.get('session_user', account);
      if (principalRow == null) {
        throw StateError('verified_customer_account_required');
      }
      final principal = SessionUser.fromJson(principalRow);
      if (!principal.isActive ||
          principal.isGuest ||
          principal.isWorkspaceOwner ||
          !principal.hasRoleFor(company, 'customer')) {
        throw StateError('verified_customer_account_required');
      }
      final localCompany = store.get('company', company);
      if (localCompany?['local_only'] != true &&
          localCompany?['local_only'] != 1) {
        throw StateError('membership_local_contract_required');
      }
      if (kind == CustomerKind.credit &&
          (customer['kind'] != 'credit' ||
              customer['credit_status'] != 'approved')) {
        throw StateError('credit_approval_required');
      }
      final orders = store.list('order');
      if (!orders.any((o) => eligibleOrder(o, company, customerId))) {
        throw StateError('approved_purchase_required');
      }
      final before = store.getScoped(
        'customer_membership',
        company,
        customerId,
      );
      final desired = {
        'customer_id': customerId,
        'company_id': company,
        'account_id': account,
        'kind': kind.name,
        'active': active,
        'archived': archived,
      };
      if (before != null &&
          desired.keys.every((k) => before[k] == desired[k])) {
        return;
      }
      final fingerprint = jsonEncode(principal.toJson());
      db.transaction(() {
        _actor(store, company);
        if (jsonEncode(
              SessionUser.fromJson(store.get('session_user', account)!)
                  .toJson(),
            ) !=
            fingerprint) {
          throw StateError('membership_context_changed');
        }
        final now = DateTime.now().toUtc().toIso8601String();
        store.put(
          type: 'customer_membership',
          scope: company,
          id: customerId,
          payload: {...desired, 'updated_at': now, 'updated_by': actor.id},
        );
        store.put(
          type: 'customer_archival',
          scope: company,
          id: customerId,
          payload: {
            'company_id': company,
            'customer_id': customerId,
            'archived': archived,
            'updated_at': now,
            'updated_by': actor.id,
          },
        );
        if (active &&
            !archived &&
            (before?['active'] != true || before?['archived'] == true)) {
          store.put(
            type: 'notification',
            id: '$company:membership:$customerId:$now',
            payload: {
              'id': 'membership:$customerId:$now',
              'company_id': company,
              '_company': company,
              'recipient_id': account,
              'type': 'customer_membership',
              'status': 'unread',
              'title_ar': 'تم تفعيل عضويتك',
              'title_en': 'Membership activated',
              'body_ar': 'مرحبًا بك ضمن عملاء المتجر المشتركين. كلمة مرورك لم تتغير؛ يمكنك تغييرها بأمان من حسابي.',
              'body_en': 'Welcome. Your password is unchanged; manage it securely in My Account.',
              'created_at': now,
              'action_path': '/account',
            },
          );
        }
        store.put(
          type: 'audit_event',
          id: 'customer-membership:$customerId:$now',
          scope: company,
          payload: {
            'actor_id': actor.id,
            'company_id': company,
            'action': 'customer.membership.updated',
            'before': before,
            'after': desired,
          },
        );
      });
    });
    ref.invalidate(customerDirectoryProvider);
  }
}
