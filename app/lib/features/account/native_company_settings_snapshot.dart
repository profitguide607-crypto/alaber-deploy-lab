import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../../core/database/local_entity_store.dart';

class NativeCompanySettingsSnapshot {
  NativeCompanySettingsSnapshot(
    this.kind,
    this.company,
    this.source,
    this.context,
  ) : json = jsonEncode(source),
      bytes = utf8.encode(jsonEncode(source));
  final String kind, company, json, context;
  final Map<String, dynamic> source;
  final List<int> bytes;
  String get hash => sha256.convert(bytes).toString();
  String get transferId => 'native-company-settings-$kind-$hash';
  int get chunks => (bytes.length + 65535) ~/ 65536;
  Map<String, dynamic> chunk(int index) {
    final part = bytes.sublist(
      index * 65536,
      min(bytes.length, (index + 1) * 65536),
    );
    return {
      'chunkIndex': index,
      'chunkHash': sha256.convert(part).toString(),
      'chunkBase64': base64Encode(part),
    };
  }
}

NativeCompanySettingsSnapshot nativeCompanySettingsSnapshot(
  LocalEntityStore store,
  String company,
  String kind,
) {
  if (!['profile', 'tax'].contains(kind)) {
    throw StateError('native_company_settings_kind_invalid');
  }
  final row = store.get('company', company);
  if (row == null || row['id'] != company) {
    throw StateError('native_company_settings_company_required');
  }
  if (kind == 'profile') {
    if (store.database.hasOutstandingSyncOperation('company', company) ||
        store.database.hasOutstandingSyncOperation(
          'company_profile',
          company,
        )) {
      throw StateError('native_company_profile_pending_source');
    }
    final profile = store.get('company_profile', company);
    final source = <String, dynamic>{
      'protocol': 'native-company-profile-source-v1',
      'companyId': company,
      'company': row,
      'profile': profile,
    };
    // Fail closed on conflicting aliases rather than silently choosing a cache.
    for (final pair in profileAliases.entries) {
      final values = <Object?>[];
      for (final r in [row, ?profile]) {
        for (final key in {pair.key, pair.value}) {
          if (r.containsKey(key)) values.add(r[key]);
        }
      }
      if (values.isNotEmpty && values.any((v) => v != values.first)) {
        throw StateError('native_company_profile_alias_conflict');
      }
    }
    return NativeCompanySettingsSnapshot(
      kind,
      company,
      source,
      jsonEncode(source),
    );
  }
  List<Map<String, dynamic>> scoped(String type) {
    final rows = <Map<String, dynamic>>[];
    for (final record in store.database.entityRecords(type)) {
      if (record['deleted'] == 1) continue;
      final r = Map<String, dynamic>.from(
        jsonDecode(record['payload_json'] as String) as Map,
      );
      if (r['_company'] != company) continue;
      if (type == 'audit_event' &&
          !{
            'tax.sales.settings',
            'tax.sales.draft',
            'tax.sales.approved',
          }.contains(r['action'])) {
        continue;
      }
      // Local tax audit payloads deliberately omit id. Bind the transfer to
      // the real storage identifier, never synthesize a new audit identity.
      final id = record['entity_id'];
      if (id is! String ||
          (r.containsKey('id') && r['id'] != id) ||
          store.database.hasOutstandingSyncOperation(type, id)) {
        throw StateError('native_company_tax_pending_source');
      }
      rows.add({...r, 'id': id});
    }
    rows.sort((a, b) => '${a['id']}'.compareTo('${b['id']}'));
    return rows;
  }

  if (store.database.hasOutstandingSyncOperation(
    'local_sales_tax_settings',
    company,
  )) {
    throw StateError('native_company_tax_pending_source');
  }
  final audits = scoped('audit_event')
      .where(
        (r) => [
          'tax.sales.settings',
          'tax.sales.draft',
          'tax.sales.approved',
        ].contains(r['action']),
      )
      .toList();
  final source = <String, dynamic>{
    'protocol': 'native-company-tax-source-v1',
    'companyId': company,
    'head': store.get('local_sales_tax_settings', company),
    'versions': scoped('local_sales_tax_version'),
    'rules': scoped('local_sales_tax_rule'),
    'audits': audits,
  };
  return NativeCompanySettingsSnapshot(
    kind,
    company,
    source,
    jsonEncode([row, source]),
  );
}

const profileAliases = {
  'name_ar': 'nameAr',
  'name_en': 'nameEn',
  'address_line': 'addressLine',
  'city': 'city',
  'country_code': 'countryCode',
  'logo_url': 'logoUrl',
};
Object? _semantic(Object? v) =>
    v is double && v.isFinite && v == v.truncateToDouble()
    ? v.toInt()
    : v is List
    ? v.map(_semantic).toList()
    : v is Map
    ? v.map((k, v) => MapEntry(k, _semantic(v)))
    : v;
String companySettingsSemanticHash(Object? value) =>
    sha256.convert(utf8.encode(jsonEncode(_semantic(value)))).toString();
const taxVersionKeys = [
  'enabled',
  'display_mode',
  'price_mode',
  'rounding_mode',
  'rounding_scope',
  'document_scope_json',
  'tax_types_json',
  'tax_treatments_json',
  'jurisdiction_code',
  'account_mapping_json',
  'effective_from',
  'revision',
  'updated_by',
];
Map<String, dynamic> _version(Map v) => {
  'id': v['id'],
  'company_id': v['_company'],
  'enabled': v['enabled'] == true ? 1 : 0,
  'display_mode': v['display_mode'],
  'price_mode': v['price_mode'],
  'rounding_mode': v['rounding_mode'],
  'rounding_scope': v['rounding_scope'],
  'document_scope_json': jsonEncode(v['document_scope']),
  'tax_types_json': jsonEncode(v['taxTypes']),
  'tax_treatments_json': jsonEncode(v['taxTreatments']),
  'jurisdiction_code': v['jurisdiction_code'],
  'account_mapping_json': '{}',
  'effective_from': v['effective_from'],
  'revision': v['revision'],
  'updated_by': v['updated_by'],
};
void validateCompanySettingsDeltas(
  NativeCompanySettingsSnapshot snapshot,
  List<dynamic> deltas,
  int count,
) {
  if (deltas.length != count || count < 1) {
    throw StateError('native_company_settings_delta_invalid');
  }
  final seen = <String>{}, source = snapshot.source;
  for (final d in deltas) {
    if (d is! Map ||
        d.length != 5 ||
        d.keys.any(
          (k) => !['kind', 'id', 'field', 'before', 'after'].contains(k),
        ) ||
        d['id'] is! String ||
        !seen.add('${d['kind']}:${d['id']}:${d['field']}')) {
      throw StateError('native_company_settings_delta_invalid');
    }
    Object? expected;
    if (d['field'] == 'source_attestation') {
      if (d['kind'] != snapshot.kind || d['id'] != snapshot.company) {
        throw StateError('native_company_settings_delta_invalid');
      }
      expected = companySettingsSemanticHash(source);
    } else if (snapshot.kind == 'profile') {
      if (d['kind'] != 'profile' || d['id'] != snapshot.company) {
        throw StateError('native_company_settings_delta_invalid');
      }
      final field = d['field'] == 'deferred_logo_reference'
          ? 'logo_url'
          : d['field'];
      if (!profileAliases.containsKey(field) ||
          field == 'logo_url' && d['field'] != 'deferred_logo_reference') {
        throw StateError('native_company_settings_delta_invalid');
      }
      final company = source['company'] as Map,
          profile = source['profile'] as Map?;
      final values = <Object?>[];
      for (final r in [company, ?profile]) {
        for (final k in {field, profileAliases[field]}) {
          if (r.containsKey(k)) values.add(r[k]);
        }
      }
      if (values.isEmpty || values.any((v) => v != values.first)) {
        throw StateError('native_company_settings_delta_invalid');
      }
      expected = field == 'country_code' && values.first is String
          ? (values.first as String).toUpperCase()
          : values.first;
    } else if (d['kind'] == 'tax_rule' && d['field'] == 'original_rule') {
      final raw = (source['rules'] as List).singleWhere(
        (r) => r['id'] == d['id'],
      ) as Map;
      final audit = (source['audits'] as List).singleWhere(
        (a) =>
            a['action'] == 'tax.sales.draft' && a['resource_id'] == raw['id'],
      ) as Map;
      expected = {
        for (final key in [
          'id',
          'code',
          'name_ar',
          'name_en',
          'tax_type',
          'treatment',
          'scope',
          'rate_bps',
          'base',
          'effective_from',
          'effective_to',
          'output_account_id',
          'source_reference',
          'approval_status',
          'created_by',
        ])
          key: raw[key],
        'company_id': snapshot.company,
        'input_account_id': null,
        'payable_account_id': null,
        'created_at': audit['at'],
      };
    } else if (d['kind'] == 'tax_rule' && d['field'] == 'approval_status') {
      final raw = (source['rules'] as List).singleWhere(
        (r) => r['id'] == d['id'],
      ) as Map;
      if (raw['approval_status'] != 'approved' || d['before'] != 'draft') {
        throw StateError('native_company_settings_delta_invalid');
      }
      expected = 'approved';
    } else if (d['kind'] == 'tax_version' && d['field'] == 'original_version') {
      final raw = (source['versions'] as List).singleWhere(
        (r) => r['id'] == d['id'],
      ) as Map;
      final audit = (source['audits'] as List).singleWhere(
        (a) =>
            a['action'] == 'tax.sales.settings' &&
            a['resource_id'] == raw['id'],
      ) as Map;
      expected = {..._version(raw), 'updated_at': audit['at']};
    } else if (d['kind'] == 'tax_head' &&
        d['id'] == snapshot.company &&
        d['field'] == 'original_head') {
      final raw = source['head'] as Map;
      if (raw['effective_from'] == null) {
        throw StateError('native_company_settings_delta_invalid');
      }
      final projection = _version(raw);
      expected = {for (final key in taxVersionKeys) key: projection[key]};
    } else if (d['kind'] == 'tax_head' &&
        d['id'] == snapshot.company &&
        d['field'] == 'explicit_unconfigured_state') {
      if (source['head'] != null &&
          (source['head']['enabled'] != false ||
              source['head']['effective_from'] != null)) {
        throw StateError('native_company_settings_delta_invalid');
      }
      expected = 'disabled_without_dates_or_approval';
    } else {
      throw StateError('native_company_settings_delta_invalid');
    }
    // JSON object key order is irrelevant to this structural comparison.
    Object? ordered(Object? v) => v is List
        ? v.map(ordered).toList()
        : v is Map
        ? {for (final k in v.keys.toList()..sort()) k: ordered(v[k])}
        : _semantic(v);
    if (jsonEncode(ordered(d['after'])) != jsonEncode(ordered(expected))) {
      throw StateError('native_company_settings_delta_invalid');
    }
  }
}
