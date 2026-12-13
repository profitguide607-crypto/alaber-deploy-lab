import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../account/sales_tax_draft_acknowledgement.dart';

/// Versioned local counterpart of the existing sales-only tax configuration.
/// Authorisation belongs to the guarded repository; no outbox/server writes.
class LocalSalesTaxPolicy {
  LocalSalesTaxPolicy(this.store, this.company);
  final LocalEntityStore store;
  final String company;
  static String today() =>
      DateTime.now().toUtc().toIso8601String().substring(0, 10);
  static void date(String value) {
    final parsed = DateTime.tryParse(value);
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value) ||
        parsed == null ||
        parsed.toIso8601String().substring(0, 10) != value) {
      throw StateError('tax_date_invalid');
    }
  }

  List<Map<String, dynamic>> rules() => store
      .list('local_sales_tax_rule')
      .where((r) => r['_company'] == company)
      .toList();
  Map<String, dynamic> disabled() => {
    'company_id': company,
    'revision': 1,
    'enabled': false,
    'display_mode': 'none',
    'price_mode': 'exclusive',
    'rounding_mode': 'half_up',
    'rounding_scope': 'line',
    'taxTypes': <String>[],
    'taxTreatments': <String>[],
    'effective_from': null,
  };
  Map<String, dynamic> head() =>
      store.get('local_sales_tax_settings', company) ?? disabled();
  Map<String, dynamic> effective(String on) {
    date(on);
    final versions =
        store
            .list('local_sales_tax_version')
            .where(
              (r) =>
                  r['_company'] == company &&
                  '${r['effective_from']}'.compareTo(on) <= 0,
            )
            .toList()
          ..sort((a, b) {
            final d = '${b['effective_from']}'.compareTo(
              '${a['effective_from']}',
            );
            return d != 0
                ? d
                : (b['revision'] as int).compareTo(a['revision'] as int);
          });
    return versions.isEmpty ? disabled() : versions.first;
  }

  Map<String, dynamic> eligible(Map<String, dynamic> settings, String on) {
    final types = settings['taxTypes'] as List? ?? [];
    final treatments = settings['taxTreatments'] as List? ?? [];
    final candidates =
        rules()
            .where(
              (r) =>
                  r['approval_status'] == 'approved' &&
                  types.contains(r['tax_type']) &&
                  (treatments.isEmpty || treatments.contains(r['treatment'])) &&
                  '${r['effective_from']}'.compareTo(on) <= 0 &&
                  (r['effective_to'] == null ||
                      '${r['effective_to']}'.compareTo(on) >= 0),
            )
            .toList()
          ..sort(
            (a, b) =>
                '${b['effective_from']}'.compareTo('${a['effective_from']}'),
          );
    final selected = <String, Map<String, dynamic>>{};
    for (final r in candidates) {
      selected.putIfAbsent('${r['tax_type']}:${r['code']}', () => r);
    }
    if (selected.length != 1) {
      throw StateError('sales_tax_rule_requires_review');
    }
    final rule = selected.values.single;
    account('${rule['output_account_id']}');
    return rule;
  }

  Map<String, dynamic> account(String id) {
    final row = store.get('ledger_account', id);
    final c = store.get('company', company);
    final currency = '${c?['functional_currency'] ?? c?['currency'] ?? ''}';
    final currencies =
        '${row?['currencies'] ?? row?['supported_currencies'] ?? row?['currency'] ?? ''}'
            .split(RegExp(r'[^A-Z]+'));
    if (row == null ||
        row['_company'] != company ||
        row['account_type'] != 'liability' ||
        !(row['is_posting'] == 1 || row['is_posting'] == true) ||
        !(row['is_active'] == 1 || row['is_active'] == true) ||
        !currencies.contains(currency)) {
      throw StateError('sales_tax_output_account_invalid');
    }
    return row;
  }

  void save(Map<String, dynamic> body, String actor) {
    final on = '${body['effectiveFrom']}';
    date(on);
    if (on.compareTo(today()) < 0 ||
        head()['revision'] != body['expectedRevision'] ||
        body['enabled'] is! bool ||
        !['none', 'summary', 'line'].contains(body['displayMode']) ||
        !['exclusive', 'inclusive'].contains(body['priceMode']) ||
        body['roundingMode'] != 'half_up' ||
        body['roundingScope'] != 'line') {
      throw StateError('sales_tax_settings_invalid_or_stale');
    }
    final scope = Map<String, dynamic>.from(body['documentScope'] as Map);
    if (scope.entries.any(
          (e) =>
              e.value is! bool ||
              !['sales', 'purchases', 'payments', 'income'].contains(e.key) ||
              (e.key != 'sales' && e.value == true),
        ) ||
        (body['enabled'] == true && scope['sales'] != true)) {
      throw StateError('sales_tax_scope_invalid');
    }
    final types = List<String>.from(body['taxTypes'] as List);
    final treatments = List<String>.from(body['taxTreatments'] as List);
    if (types.any((t) => !['sales', 'vat', 'gst'].contains(t)) ||
        treatments.any(
          (t) =>
              !['standard', 'zero_rated', 'exempt', 'out_of_scope'].contains(t),
        )) {
      throw StateError('sales_tax_types_invalid');
    }
    final next = {
      'id': company,
      '_company': company,
      'company_id': company,
      'revision': (head()['revision'] as int) + 1,
      'enabled': body['enabled'],
      'display_mode': body['displayMode'],
      'price_mode': body['priceMode'],
      'rounding_mode': 'half_up',
      'rounding_scope': 'line',
      'taxTypes': types,
      'taxTreatments': treatments,
      'jurisdiction_code': body['jurisdictionCode']?.toString().trim(),
      'document_scope': scope,
      'effective_from': on,
      'updated_by': actor,
      'immutable': true,
    };
    if (next['enabled'] == true) eligible(next, on);
    store.database.transaction(() {
      final id = '$company:${next['revision']}';
      if (store.get('local_sales_tax_version', id) != null) {
        throw StateError('sales_tax_version_collision');
      }
      store.put(
        type: 'local_sales_tax_version',
        id: id,
        payload: {...next, 'id': id},
      );
      store.put(type: 'local_sales_tax_settings', id: company, payload: next);
      audit(actor, 'tax.sales.settings', id, next);
    });
  }

  void addDraft(Map<String, dynamic> body, String actor) {
    final on = '${body['effectiveFrom']}';
    date(on);
    final end = body['effectiveTo']?.toString();
    if (end != null) date(end);
    final treatment = body['treatment'];
    final rate = body['rateBps'];
    if (!RegExp(r'^[A-Z][A-Z0-9_.-]{1,40}$').hasMatch('${body['code']}') ||
        on.compareTo(today()) < 0 ||
        (end != null && end.compareTo(on) < 0) ||
        !['sales', 'vat', 'gst'].contains(body['taxType']) ||
        body['scope'] != 'sales' ||
        body['base'] != 'net' ||
        ![
          'standard',
          'zero_rated',
          'exempt',
          'out_of_scope',
        ].contains(treatment) ||
        (['standard', 'zero_rated'].contains(treatment)
            ? rate is! int ||
                  rate < 0 ||
                  rate > 10000 ||
                  (treatment == 'zero_rated' && rate != 0)
            : rate != null) ||
        '${body['nameAr']}'.trim().length < 2 ||
        '${body['nameAr']}'.length > 120 ||
        '${body['nameEn']}'.trim().length < 2 ||
        '${body['nameEn']}'.length > 120 ||
        '${body['sourceReference'] ?? ''}'.trim().length < 2 ||
        '${body['sourceReference']}'.length > 500 ||
        (body['approvalStatus'] ?? 'draft') != 'draft') {
      throw StateError('sales_tax_draft_invalid');
    }
    account('${body['outputAccountId']}');
    if (rules().any(
      (r) => r['code'] == body['code'] && r['effective_from'] == on,
    )) {
      throw StateError('sales_tax_draft_duplicate');
    }
    final id = '$company:${body['code']}:$on';
    final row = {
      'id': id,
      '_company': company,
      'company_id': company,
      'code': body['code'],
      'name_ar': body['nameAr'],
      'name_en': body['nameEn'],
      'tax_type': body['taxType'],
      'treatment': treatment,
      'scope': 'sales',
      'base': 'net',
      'rate_bps': rate,
      'ratePercent': rate == null ? null : (rate as int) / 100,
      'effective_from': on,
      'effective_to': end,
      'output_account_id': body['outputAccountId'],
      'source_reference': body['sourceReference'],
      'approval_status': 'draft',
      'created_by': actor,
    };
    store.database.transaction(() {
      final auditId = 'tax.sales.draft:$id';
      if (store.get('local_sales_tax_rule', id) != null ||
          store.get('audit_event', auditId) != null ||
          store.database.hasOutstandingSyncOperation(
            'local_sales_tax_rule',
            id,
          ) ||
          store.database.hasOutstandingSyncOperation('audit_event', auditId)) {
        throw StateError('sales_tax_draft_pending_or_identity_collision');
      }
      store.put(type: 'local_sales_tax_rule', id: id, payload: row);
      audit(actor, 'tax.sales.draft', id, row);
      SalesTaxDraftAcknowledgement.verify(
        store.get('local_sales_tax_rule', id),
        company,
        body,
      );
      final recorded = store.get('audit_event', auditId);
      if (recorded == null ||
          recorded['_company'] != company ||
          recorded['actor_id'] != actor ||
          recorded['resource_id'] != id ||
          recorded['action'] != 'tax.sales.draft' ||
          recorded['data'] is! Map) {
        throw StateError('sales_tax_draft_audit_not_recorded');
      }
      SalesTaxDraftAcknowledgement.verify(recorded['data'], company, body);
    });
  }

  void approve(String id, String reason, String actor) {
    final row = store.get('local_sales_tax_rule', id);
    if (row == null ||
        row['_company'] != company ||
        reason.trim().length < 5 ||
        reason.length > 500) {
      throw StateError('sales_tax_approval_invalid');
    }
    if (row['approval_status'] == 'approved') return;
    if (row['approval_status'] != 'draft' ||
        '${row['effective_from']}'.compareTo(today()) < 0) {
      throw StateError('sales_tax_draft_expired');
    }
    account('${row['output_account_id']}');
    if (rules().any(
      (r) =>
          r['approval_status'] == 'approved' &&
          r['code'] != row['code'] &&
          '${r['effective_from']}'.compareTo(
                '${row['effective_to'] ?? '9999-12-31'}',
              ) <=
              0 &&
          '${r['effective_to'] ?? '9999-12-31'}'.compareTo(
                '${row['effective_from']}',
              ) >=
              0,
    )) {
      throw StateError('sales_tax_overlapping_rules');
    }
    store.database.transaction(() {
      store.put(
        type: 'local_sales_tax_rule',
        id: id,
        payload: {
          ...row,
          'approval_status': 'approved',
          'approved_by': actor,
          'approval_reason': reason.trim(),
          'immutable': true,
        },
      );
      audit(actor, 'tax.sales.approved', id, {
        'reason': reason.trim(),
        'before': row,
      });
    });
  }

  void audit(
    String actor,
    String action,
    String id,
    Map<String, dynamic> data,
  ) => store.put(
    type: 'audit_event',
    id: '$action:$id',
    payload: {
      '_company': company,
      'actor_id': actor,
      'action': action,
      'resource_id': id,
      'data': data,
      'at': DateTime.now().toUtc().toIso8601String(),
    },
  );
}
