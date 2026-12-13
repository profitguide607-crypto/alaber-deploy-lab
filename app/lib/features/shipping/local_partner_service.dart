import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'carrier_commission.dart';
import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/database/repository_write_scope.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../auth/auth_repository.dart';
import '../accounting/chart_of_accounts_repository.dart';
import '../accounting/payment_destination_store.dart';

final localPartnerServiceProvider = Provider(LocalPartnerService.new);

/// Local service providers are not workspace companies and never enter outbox.
class LocalPartnerService {
  LocalPartnerService(this.ref);
  final Ref ref;
  static const type = 'local_service_partner';
  LocalEntityStore get store =>
      LocalEntityStore(ref.read(localDatabaseProvider).requireValue);

  bool allowed(String company, String kind) {
    try {
      final db = ref.read(localDatabaseProvider).asData?.value;
      var user = ref.read(sessionProvider).asData?.value;
      if (db == null ||
          user == null ||
          db.isClosed ||
          ref.read(selectedCompanyProvider) != company) {
        return false;
      }
      if (user.isLocalOnly) {
        final saved = LocalEntityStore(db).get('session_user', user.id);
        if (saved == null) return false;
        user = SessionUser.fromJson(saved);
      }
      final row = LocalEntityStore(db).get('company', company);
      return (row?['local_only'] == true || row?['local_only'] == 1) &&
          user.isActive &&
          !user.isGuest &&
          !user.mustChangePassword &&
          (kind == 'carrier'
              ? user.hasPermissionFor(company, 'companies:manage') &&
                    user.hasPermissionFor(company, 'accounting:read')
              : kind == 'source' &&
                    user.hasPermissionFor(company, 'marketplace:manage'));
    } catch (_) {
      return false;
    }
  }

  List<Map<String, dynamic>> list(
    String company,
    String kind, {
    bool activeOnly = false,
  }) {
    if (!allowed(company, kind)) return [];
    return store
        .list(type)
        .where(
          (r) =>
              r['company_id'] == company &&
              r['kind'] == kind &&
              (!activeOnly || r['active'] == true),
        )
        .toList();
  }

  List<Map<String, dynamic>> accounts(String company, String accountType) =>
      store
          .list('ledger_account')
          .where(
            (r) =>
                r['_company'] == company &&
                r['account_type'] == accountType &&
                (r['is_active'] == true || r['is_active'] == 1) &&
                (r['is_posting'] == true || r['is_posting'] == 1),
          )
          .toList();

  Future<void> save(
    String company,
    String kind,
    Map<String, dynamic> input, {
    String? id,
  }) => runRepositoryWork(ref, () async {
    final name = '${input['name'] ?? ''}'.trim();
    if (name.isEmpty || name.length > 160) {
      throw StateError('partner_name_required');
    }
    for (final field in [
      'phone',
      'area',
      'route',
      'reference',
      'catalog_sku',
      'notes',
    ]) {
      if ('${input[field] ?? ''}'.length > (field == 'notes' ? 1000 : 200)) {
        throw StateError('partner_field_too_long');
      }
    }
    final key =
        id ?? '$company:partner-${DateTime.now().microsecondsSinceEpoch}';
    final old = store.get(type, key);
    if (id != null &&
        (old == null || old['company_id'] != company || old['kind'] != kind)) {
      throw StateError('partner_scope_changed');
    }
    if (id != null && input['_revision'] != old?['revision']) {
      throw StateError('partner_revision_changed');
    }
    final revision = (old?['revision'] as int? ?? 0) + 1;
    final row = <String, dynamic>{
      'id': key,
      'company_id': company,
      'kind': kind,
      'name': name,
      for (final field in [
        'phone',
        'area',
        'route',
        'reference',
        'catalog_sku',
        'notes',
      ])
        field: '${input[field] ?? ''}'.trim(),
      'active': old?['active'] ?? true,
      'revision': revision,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
      'actor_id': ref.read(sessionProvider).asData!.value!.id,
    };
    if (kind == 'carrier') {
      final code = '${input['currency'] ?? ''}';
      final ledgers = accounts(
        company,
        'liability',
      ).where((r) => r['id'] == input['ledger_id']).toList();
      final expense = accounts(
        company,
        'expense',
      ).where((r) => r['id'] == input['expense_id']).toList();
      if (ledgers.length != 1 ||
          expense.length != 1 ||
          !RegExp(r'^[A-Z]{3}$').hasMatch(code)) {
        throw StateError('carrier_accounts_required');
      }
      for (final ledger in [ledgers.single, expense.single]) {
        if (!paymentCurrencyCodes(
          ledger['currencies'] ??
              ledger['supported_currencies'] ??
              ledger['currency'],
        ).contains(code)) {
          throw StateError('carrier_currency_not_supported');
        }
      }
      final flat = input['flat_minor'];
      final bps = input['rate_bps'];
      if (flat is! int ||
          flat < 0 ||
          flat > 1000000000000 ||
          bps is! int ||
          bps < 0 ||
          bps > 10000 ||
          !{'fixed', 'products', 'delivery'}.contains(input['basis']) ||
          (input['basis'] == 'fixed' && bps != 0)) {
        throw StateError('carrier_agreement_invalid');
      }
      row.addAll({
        'currency': code,
        'ledger_id': ledgers.single['id'],
        'ledger_code': ledgers.single['code'],
        'expense_id': expense.single['id'],
        'expense_code': expense.single['code'],
        'basis': input['basis'],
        'flat_minor': flat,
        'rate_bps': bps,
        'effective_at': row['updated_at'],
        'earned_on': 'customer_receipt',
        'refund_policy': 'earned_service_not_automatically_reversed',
      });
    }
    store.database.transaction(() {
      store.put(type: type, id: key, payload: row);
      store.put(
        type: 'local_partner_revision',
        id: '$key:$revision',
        payload: {...row},
      );
      store.put(
        type: 'audit_event',
        id: 'partner:$key:$revision',
        payload: {...row, 'action': 'local_partner_saved'},
      );
    });
  }, isAllowed: () => allowed(company, kind));

  Future<void> archive(
    String company,
    String kind,
    String id,
  ) => runRepositoryWork(ref, () async {
    final row = store.get(type, id);
    if (row == null || row['company_id'] != company || row['kind'] != kind) {
      throw StateError('partner_scope_changed');
    }
    final at = DateTime.now().toUtc().toIso8601String();
    store.database.transaction(() {
      store.put(
        type: type,
        id: id,
        payload: {...row, 'active': row['active'] != true, 'updated_at': at},
      );
      store.put(
        type: 'audit_event',
        id: 'partner-active:$id:$at',
        payload: {
          'company_id': company,
          'partner_id': id,
          'actor_id': ref.read(sessionProvider).asData!.value!.id,
          'active': row['active'] != true,
          'at': at,
        },
      );
    });
  }, isAllowed: () => allowed(company, kind));

  bool _freshPermission(String company, String permission) {
    final session = ref.read(sessionProvider).asData?.value;
    if (session == null) return false;
    final saved = session.isLocalOnly
        ? store.get('session_user', session.id)
        : null;
    if (session.isLocalOnly && saved == null) return false;
    final actor = saved == null ? session : SessionUser.fromJson(saved);
    return actor.isActive &&
        !actor.isGuest &&
        !actor.mustChangePassword &&
        actor.hasPermissionFor(company, permission);
  }

  Future<void> bindOrder(String company, String orderId, String partnerId) =>
      runRepositoryWork(
        ref,
        () async {
          CarrierCommission.bind(
            store,
            company,
            orderId,
            partnerId,
            ref.read(sessionProvider).asData!.value!.id,
          );
        },
        isAllowed: () =>
            allowed(company, 'carrier') &&
            _freshPermission(company, 'orders:write'),
      );

  Future<void> prepareCarrierAccounts(String company) => runRepositoryWork(
    ref,
    () async {
      final repo = ref.read(chartOfAccountsRepositoryProvider);
      final parents = store
          .list('ledger_account')
          .where(
            (r) =>
                r['_company'] == company &&
                r['account_type'] == 'liability' &&
                r['code'] == '2000' &&
                r['is_posting'] != true &&
                r['is_posting'] != 1,
          )
          .toList();
      if (parents.length != 1) throw StateError('liability_parent_required');
      final companyRow = store.get('company', company);
      final currency =
          '${companyRow?['functional_currency'] ?? companyRow?['currency'] ?? ''}';
      if (!RegExp(r'^[A-Z]{3}$').hasMatch(currency)) {
        throw StateError('company_currency_required');
      }
      for (var n = 1; n <= 2; n++) {
        final name = 'شركة توصيل رقم $n';
        final matches = accounts(
          company,
          'liability',
        ).where((r) => r['name_ar'] == name).toList();
        if (matches.length > 1) {
          throw StateError('duplicate_carrier_account_requires_review');
        }
        final account = matches.isNotEmpty
            ? matches.single
            : await repo.createAccount(company, {
                'nameAr': name,
                'nameEn': 'Delivery company $n',
                'parentAccountId': parents.single['id'],
                'accountType': 'liability',
                'normalBalance': 'credit',
                'isPosting': true,
                'currencyMode': 'multi',
              });
        await repo.addCurrency(company, '${account['id']}', currency);
      }
    },
    isAllowed: () =>
        allowed(company, 'carrier') &&
        _freshPermission(company, 'accounting:write'),
  );
}
