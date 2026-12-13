import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'native_definition_manifest.dart';

// Wire contracts mirror existing server consumers, never translated role names.
// The server rechecks provenance, metadata, uniqueness and currency support.
const nativeAccountKeyContracts = <String, (String, String, bool)>{
  'assets': ('asset', 'debit', false),
  'receivables': ('asset', 'debit', false),
  'inventory': ('asset', 'debit', false),
  'liabilities': ('liability', 'credit', false),
  'equity': ('equity', 'credit', false),
  'revenue': ('revenue', 'credit', false),
  'expenses': ('expense', 'debit', false),
  'cash': ('asset', 'debit', true),
  'payables': ('liability', 'credit', true),
  'customer_credits': ('liability', 'credit', true),
  'capital': ('equity', 'credit', true),
  'opening_balance': ('equity', 'credit', true),
  'sales': ('revenue', 'credit', true),
  'sales_returns': ('revenue', 'debit', true),
  'cogs': ('expense', 'debit', true),
  'inventory_adjustments': ('expense', 'debit', true),
  'inventory_transit': ('asset', 'debit', true),
  'customer_advances': ('liability', 'credit', true),
  'tax:input': ('asset', 'debit', true),
  'tax:output': ('liability', 'credit', true),
  'commissions_expense': ('expense', 'debit', true),
  'commissions_payable': ('liability', 'credit', true),
};

String nativeAccountKeyHash(Object? value) =>
    sha256.convert(utf8.encode(jsonEncode(value))).toString();

bool nativeAccountKeyEligible(Map account, String company, String key) {
  final contract = nativeAccountKeyContracts[key];
  return contract != null &&
      account['companyId'] == company &&
      account['active'] == true &&
      account['type'] == contract.$1 &&
      account['normalBalance'] == contract.$2 &&
      account['posting'] == contract.$3 &&
      (account['systemKey'] == null || account['systemKey'] == key);
}

/// No automatic selection or inference, no writes to local/source definitions.
List<Map<String, dynamic>> nativeAccountKeyBindings(
  NativeDefinitionTransfer transfer,
  String company,
  Map<String, String> selected,
) {
  final accounts = transfer.manifest['accounts'] as List;
  if (selected.isEmpty ||
      !(transfer.manifest['companies'] as List).any(
        (c) => c['id'] == company,
      )) {
    throw StateError('native_account_key_selection_required');
  }
  final used = <String>{}, bindings = <Map<String, dynamic>>[];
  for (final key in selected.keys.toList()..sort()) {
    final matches = accounts.where((a) => a['id'] == selected[key]).toList();
    if (matches.length != 1 ||
        !used.add(selected[key]!) ||
        !nativeAccountKeyEligible(matches.single as Map, company, key)) {
      throw StateError('native_account_key_selection_invalid');
    }
    final a = matches.single as Map;
    bindings.add({
      'companyId': company,
      'accountId': a['id'],
      'key': key,
      'expected': {
        'code': a['code'],
        'nameAr': a['nameAr'],
        'nameEn': a['nameEn'],
        'type': a['type'],
        'normalBalance': a['normalBalance'],
        'posting': a['posting'],
        'active': a['active'],
        'parentId': a['parentId'],
        'currencyMode': a['currencyMode'],
        'currencies': List<String>.from(a['currencies'] as List)..sort(),
        'sourceKey': a['systemKey'],
      },
    });
  }
  // Detach nested values from the caller and immutable source manifest.
  return List<Map<String, dynamic>>.from(jsonDecode(jsonEncode(bindings)));
}

/// Fail closed before showing an approvable delta; authenticated receipts are
/// still checked against the exact user selection, not merely a server count.
void validateNativeAccountKeyDeltas(
  List<Map<String, dynamic>> bindings,
  List<dynamic> deltas,
  int changed,
) {
  if (deltas.length != bindings.length || changed < 1) {
    throw StateError('native_account_key_delta_invalid');
  }
  var actual = 0;
  for (var i = 0; i < bindings.length; i++) {
    final b = bindings[i], e = b['expected'] as Map, d = deltas[i];
    if (d is! Map ||
        d.keys.toSet().difference({
          'company_id',
          'account_id',
          'code',
          'name_ar',
          'name_en',
          'key',
          'before',
          'after',
        }).isNotEmpty ||
        d.length != 8 ||
        d['company_id'] != b['companyId'] ||
        d['account_id'] != b['accountId'] ||
        d['code'] != e['code'] ||
        d['name_ar'] != e['nameAr'] ||
        d['name_en'] != e['nameEn'] ||
        d['key'] != b['key'] ||
        d['after'] != b['key'] ||
        (d['before'] != null && d['before'] != b['key'])) {
      throw StateError('native_account_key_delta_invalid');
    }
    if (d['before'] == null) actual++;
  }
  if (actual != changed) throw StateError('native_account_key_delta_invalid');
}
