import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/database/repository_write_scope.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../auth/auth_repository.dart';
import 'purchase_posting.dart';

/// The existing screen delegates authorization and scoped maintenance writes
/// to a provider Ref; a WidgetRef is not a repository authorization boundary.
class LocalPurchasePostingRepository {
  LocalPurchasePostingRepository(this.ref);
  final Ref ref;
  bool allowed(String company, LocalEntityStore store, String actor) {
    final user = ref.read(sessionProvider).asData?.value;
    if (user == null ||
        user.id != actor ||
        !user.isLocalOnly ||
        user.isGuest ||
        !user.isActive ||
        user.mustChangePassword ||
        ref.read(selectedCompanyProvider) != company ||
        !identical(
          ref.read(localDatabaseProvider).asData?.value,
          store.database,
        )) {
      return false;
    }
    final saved = store.get('session_user', actor);
    if (saved == null) return false;
    final live = SessionUser.fromJson(saved);
    return live.id == actor &&
        live.isActive &&
        !live.isGuest &&
        !live.mustChangePassword &&
        live.hasPermissionFor(company, 'purchasing:write');
  }

  bool canManageSupplier(String company, LocalEntityStore store, String actor) {
    if (!allowed(company, store, actor)) return false;
    final live = SessionUser.fromJson(store.get('session_user', actor)!);
    return live.hasPermissionFor(company, 'companies:manage');
  }

  /// تعديل اسم مورد مسجّل أو حسابه التحليلي دون لمس قيوده المرحّلة:
  /// نفس المعرّف يبقى، والحساب الجديد يطبق على الفواتير الجديدة فقط.
  Future<String> updateSupplier(
    String company,
    LocalEntityStore store,
    String actor,
    String supplierId,
    String name,
    String accountCode,
  ) => runRepositoryWork(ref, () async {
    final engine = PurchasePostingEngine(store);
    final base = engine.previewSupplierAccount(company, accountCode);
    final title = name.trim();
    final key = '$company:$supplierId';
    final row = store.get('supplier_partner', key);
    if (row == null ||
        row['partner_type'] != 'supplier' ||
        row['approval_status'] != 'approved' ||
        title.length < 2 ||
        title.length > 160) {
      throw StateError('purchase_supplier_update_invalid');
    }
    final duplicate = store
        .list('supplier_partner')
        .any(
          (r) =>
              '${r['id']}' != supplierId &&
              (r['_company'] ?? r['company_id']) == company &&
              '${r['display_name']}'.trim() == title,
        );
    if (duplicate) {
      throw StateError('purchase_supplier_name_invalid_or_duplicate');
    }
    store.database.transaction(() {
      if (store.database.hasOutstandingSyncOperation(
        'supplier_partner',
        key,
      )) {
        throw StateError('purchase_evidence_collision');
      }
      store.put(
        type: 'supplier_partner',
        id: key,
        payload: {
          ...row,
          'display_name': title,
          'payable_account_id': base['id'],
          'default_currency': base['currency'],
        },
      );
    });
    return supplierId;
  });

  Future<String> registerSupplier(
    String company,
    LocalEntityStore store,
    String actor,
    String name,
    String accountCode,
  ) => runRepositoryWork(ref, () async {
    final engine = PurchasePostingEngine(store);
    final base = engine.previewSupplierAccount(company, accountCode);
    final title = name.trim();
    if (title.length < 2 ||
        title.length > 160 ||
        store
            .list('supplier_partner')
            .any(
              (r) =>
                  (r['_company'] ?? r['company_id']) == company &&
                  '${r['display_name']}'.trim() == title,
            )) {
      throw StateError('purchase_supplier_name_invalid_or_duplicate');
    }
    final id = 'supplier-local-${DateTime.now().microsecondsSinceEpoch}';
    store.database.transaction(() {
      final key = '$company:$id';
      if (store.get('supplier_partner', key) != null ||
          store.database.hasOutstandingSyncOperation('supplier_partner', key)) {
        throw StateError('purchase_evidence_collision');
      }
      store.put(
        type: 'supplier_partner',
        id: key,
        payload: {
          'id': id,
          '_company': company,
          'company_id': company,
          'display_name': title,
          'partner_type': 'supplier',
          'approval_status': 'approved',
          'approved_by': actor,
          'approval_scope': 'local_company_manager',
          'local_only': true,
          'payable_account_id': base['id'],
          'default_currency': base['currency'],
        },
      );
      if (store.get('supplier_partner', key)?['approved_by'] != actor) {
        throw StateError('purchase_atomic_write_not_persisted');
      }
      store.put(
        type: 'audit_event',
        id: 'supplier:$key',
        payload: {
          'company_id': company,
          'actor_id': actor,
          'action': 'local_supplier_registered_and_approved',
          'supplier_id': id,
          'at': DateTime.now().toUtc().toIso8601String(),
        },
      );
    });
    return id;
  }, isAllowed: () => canManageSupplier(company, store, actor));

  bool canPostMonetary(String company, LocalEntityStore store, String actor) {
    if (!allowed(company, store, actor)) return false;
    return SessionUser.fromJson(store.get('session_user', actor)!)
        .hasPermissionFor(company, 'accounting:write');
  }

  Future<Map<String, dynamic>> postSupplierFxCorrection({
    required String company,
    required LocalEntityStore store,
    required String actor,
    required String invoiceId,
    required String reason,
    required Map<String, dynamic> reviewed,
  }) => runRepositoryWork(
    ref,
    () async => PurchasePostingEngine(store).postSupplierFxCorrection(
      company: company,
      invoiceId: invoiceId,
      actor: actor,
      reason: reason,
      reviewed: reviewed,
    ),
    isAllowed: () => canPostMonetary(company, store, actor),
  );

  Future<Map<String, dynamic>> postMonetary({
    required String company,
    required LocalEntityStore store,
    required String actor,
    required String invoiceId,
    required String operationId,
    required String reason,
    required Map<String, dynamic> reviewed,
  }) => runRepositoryWork(
    ref,
    () async => PurchasePostingEngine(store).postMonetary(
      company: company,
      invoiceId: invoiceId,
      operationId: operationId,
      actor: actor,
      reason: reason,
      reviewed: reviewed,
    ),
    isAllowed: () => canPostMonetary(company, store, actor),
  );

  Future<Map<String, dynamic>> postCash({
    required String company,
    required LocalEntityStore store,
    required String actor,
    required String operationId,
    required String reference,
    required String reason,
    required Map<String, dynamic> reviewed,
  }) => runRepositoryWork(
    ref,
    () async => PurchasePostingEngine(store).postCash(
      company: company,
      actor: actor,
      operationId: operationId,
      reference: reference,
      reason: reason,
      reviewed: reviewed,
    ),
    isAllowed: () => canPostMonetary(company, store, actor),
  );

  Future<PurchasePosting> post(
    String company,
    LocalEntityStore store,
    String actor,
    PurchasePosting Function() action, {
    bool financialReturn = false,
  }) => runRepositoryWork(
    ref,
    () async => action(),
    isAllowed: () => financialReturn
        ? canPostMonetary(company, store, actor)
        : allowed(company, store, actor),
  );
}

final localPurchasePostingRepositoryProvider =
    Provider<LocalPurchasePostingRepository>(
      (ref) => LocalPurchasePostingRepository(ref),
    );
