import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/networking/api_client.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/database/repository_write_scope.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../auth/auth_repository.dart';
import '../accounting/local_sales_tax_policy.dart';
import 'sales_tax_draft_acknowledgement.dart';

import 'package:dio/dio.dart';

import '../accounting/local_cost_policy.dart';

/// Existing company/profile and tax screens share scoped, non-optimistic IO.
class CommercialSettingsRepository {
  CommercialSettingsRepository(this.ref);
  final Ref ref;
  bool _allowed(String company) {
    final db = ref.read(localDatabaseProvider).asData?.value;
    final user = ref.read(sessionProvider).asData?.value;
    if (db == null ||
        user == null ||
        user.isGuest ||
        !user.isActive ||
        user.mustChangePassword ||
        ref.read(selectedCompanyProvider) != company) {
      return false;
    }
    final saved = user.isLocalOnly
        ? LocalEntityStore(db).get('session_user', user.id)
        : null;
    if (user.isLocalOnly && saved == null) return false;
    final actor = saved == null ? user : SessionUser.fromJson(saved);
    return actor.isActive &&
        !actor.mustChangePassword &&
        actor.hasPermissionFor(company, 'companies:manage') &&
        actor.hasPermissionFor(company, 'accounting:write');
  }

  Future<T> _work<T>(
    String company,
    Future<T> Function(LocalEntityStore) work,
  ) {
    final network = ref.read(networkSettingsProvider);
    final base = requireValidApiBaseUrl(ref.read(dioProvider).options.baseUrl);
    bool current() =>
        _allowed(company) &&
        identical(network, ref.read(networkSettingsProvider)) &&
        base == requireValidApiBaseUrl(ref.read(dioProvider).options.baseUrl);
    return runRepositoryWork(ref, () async {
      final db = await ref.read(localDatabaseProvider.future);
      if (!current()) throw StateError('commercial_destination_changed');
      return work(LocalEntityStore(db));
    }, isAllowed: current);
  }

  bool _local(LocalEntityStore store, String company) {
    final row = store.get('company', company);
    return row?['local_only'] == true || row?['local_only'] == 1;
  }

  void _online(LocalEntityStore store, String company) {
    if (_local(store, company)) {
      throw StateError('sales_tax_local_contract_pending');
    }
    if (!ref.read(networkSettingsProvider).allowsNetwork ||
        store.database.requiresRestoreReview) {
      throw StateError('commercial_settings_online_required');
    }
  }

  Future<Map<String, dynamic>> policy(String company) => _work(company, (
    store,
  ) async {
    if (_local(store, company)) {
      return store.get('company_accounting_policy', company) ??
          {
            'company_id': company,
            'local_only': true,
            'revision': 0,
            'accounting_basis': 'accrual',
            'inventory_method': 'weighted_average',
            'fiscal_starts_on': null,
            'fiscal_ends_on': null,
          };
    }
    _online(store, company);
    return (await ref
            .read(dioProvider)
            .get<Map<String, dynamic>>(
              '/companies/${Uri.encodeComponent(company)}/accounting-policy',
            ))
        .data!;
  });
  Future<void> savePolicy(
    String company,
    Map<String, dynamic> body,
  ) => _work(company, (store) async {
    final start = body['fiscalStartsOn'] as String;
    final end = body['fiscalEndsOn'] as String;
    if (fiscalEndFor(start) != end ||
        body['accountingBasis'] != 'accrual' ||
        body['inventoryMethod'] != 'weighted_average') {
      throw StateError('invalid_twelve_month_policy');
    }
    if (!_local(store, company)) {
      _online(store, company);
      await ref
          .read(dioProvider)
          .patch(
            '/companies/${Uri.encodeComponent(company)}/accounting-policy',
            data: body,
          );
      return;
    }
    final old = store.get('company_accounting_policy', company);
    if ((old?['revision'] ?? 0) != body['expectedRevision']) {
      throw StateError('policy_revision_changed');
    }
    if (old != null &&
        old['fiscal_starts_on'] != start &&
        store
            .list('catalog_journal_entry')
            .any((r) => (r['_company'] ?? r['company_id']) == company)) {
      throw StateError('used_fiscal_anchor_locked');
    }
    if (store.database.hasOutstandingSyncOperation(
      'company_accounting_policy',
      company,
    )) {
      throw StateError('policy_pending_sync_requires_review');
    }
    final companyRow = store.get('company', company)!;
    final currency =
        '${companyRow['functional_currency'] ?? companyRow['currency'] ?? ''}';
    final actorId = ref.read(sessionProvider).asData!.value!.id;
    final mapping = LocalCostPolicy(
      store,
      company,
    ).changes(body, actorId, currency);
    store.database.transaction(() {
      store.put(
        type: 'company_accounting_policy',
        id: company,
        payload: {
          ...?old,
          ...mapping,
          'id': company,
          '_company': company,
          'company_id': company,
          'revision': (old?['revision'] as int? ?? 0) + 1,
          'fiscal_starts_on': start,
          'fiscal_ends_on': end,
          'accounting_basis': 'accrual',
          'inventory_method': 'weighted_average',
          'local_only': true,
        },
      );
      if (store.get('company_accounting_policy', company)?['revision'] !=
          (old?['revision'] as int? ?? 0) + 1) {
        throw StateError('policy_write_not_persisted');
      }
      final actor = ref.read(sessionProvider).asData!.value!;
      store.put(
        type: 'audit_event',
        id: 'policy:$company:${DateTime.now().microsecondsSinceEpoch}',
        payload: {
          '_company': company,
          'actor_id': actor.id,
          'action': 'accounting.policy.updated',
          'before': old,
          'after': body,
          'created_at': DateTime.now().toUtc().toIso8601String(),
        },
      );
    });
  });
  Future<Map<String, dynamic>> tax(String company) =>
      _work(company, (store) async {
        if (_local(store, company)) {
          final policy = LocalSalesTaxPolicy(store, company);
          return {'settings': policy.head(), 'rules': policy.rules()};
        }
        _online(store, company);
        final dio = ref.read(dioProvider);
        final path = '/companies/${Uri.encodeComponent(company)}/tax';
        final settings = (await dio.get<Map<String, dynamic>>('$path/settings'))
            .data!;
        final rules = (await dio.get<List<dynamic>>('$path/rules')).data ?? [];
        return {'settings': settings, 'rules': rules};
      });
  Future<void> saveTax(String company, Map<String, dynamic> body) =>
      _work(company, (store) async {
        if (_local(store, company)) {
          LocalSalesTaxPolicy(
            store,
            company,
          ).save(body, ref.read(sessionProvider).asData!.value!.id);
          return;
        }
        _online(store, company);
        await ref
            .read(dioProvider)
            .patch(
              '/companies/${Uri.encodeComponent(company)}/tax/settings',
              data: body,
            );
      });
  Future<void> addSalesRule(String company, Map<String, dynamic> body) {
    final draft = Map<String, dynamic>.unmodifiable(body);
    if (draft['approvalStatus'] != 'draft' ||
        draft['scope'] != 'sales' ||
        draft['base'] != 'net') {
      return Future.error(StateError('sales_tax_draft_only'));
    }
    return _work(company, (store) async {
      if (_local(store, company)) {
        LocalSalesTaxPolicy(
          store,
          company,
        ).addDraft(draft, ref.read(sessionProvider).asData!.value!.id);
        return;
      }
      _online(store, company);
      final response = await ref
          .read(dioProvider)
          .post(
            '/companies/${Uri.encodeComponent(company)}/tax/rules',
            data: draft,
            options: Options(followRedirects: false),
          );
      SalesTaxDraftAcknowledgement.verify(response.data, company, draft);
    });
  }

  Future<void> approveSalesRule(
    String company,
    String rule,
    String reason,
  ) => _work(company, (store) async {
    if (_local(store, company)) {
      LocalSalesTaxPolicy(
        store,
        company,
      ).approve(rule, reason, ref.read(sessionProvider).asData!.value!.id);
      return;
    }
    _online(store, company);
    await ref
        .read(dioProvider)
        .post(
          '/companies/${Uri.encodeComponent(company)}/tax/rules/${Uri.encodeComponent(rule)}/approve',
          data: {'reason': reason},
        );
  });
}

String fiscalEndFor(String value) {
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
    throw StateError('invalid_fiscal_date');
  }
  final date = DateTime.parse(value);
  if (date.toIso8601String().substring(0, 10) != value) {
    throw StateError('invalid_fiscal_date');
  }
  final last = DateTime.utc(date.year + 1, date.month + 1, 0).day;
  final next = DateTime.utc(
    date.year + 1,
    date.month,
    date.day > last ? last : date.day,
  );
  return next
      .subtract(const Duration(days: 1))
      .toIso8601String()
      .substring(0, 10);
}

final commercialSettingsRepositoryProvider = Provider(
  (ref) => CommercialSettingsRepository(ref),
);
