part of 'native_definition_manifest.dart';

/// One validated read-only projection shared by transfer and owner review.
List<Map<String, dynamic>> nativeCostCenterDefinitions(
  LocalEntityStore store,
  Set<String> companies,
) {
  final result = <Map<String, dynamic>>[];
  for (final row in store.list('cost_center')) {
    final company = row['_company'] ?? row['company_id'] ?? row['companyId'];
    if (![
      '_company',
      'company_id',
      'companyId',
    ].any((key) => companies.contains(row[key]))) {
      continue;
    }
    if (!companies.contains(company)) {
      throw StateError('native_cost_center_scope_requires_review');
    }
    for (final key in ['_company', 'company_id', 'companyId']) {
      if (row[key] != null && row[key] != company) {
        throw StateError('native_cost_center_scope_requires_review');
      }
    }
    if (row['local_pending'] != null &&
        row['local_pending'] != false &&
        row['local_pending'] != 0) {
      throw StateError('native_cost_center_pending_requires_review');
    }
    final code = _text(row, 'code'),
        ar = _text(row, 'name_ar'),
        en = _text(row, 'name_en'),
        type = _text(row, 'center_type');
    if (code.length < 2 ||
        code.length > 32 ||
        ar.length < 2 ||
        ar.length > 120 ||
        en.length < 2 ||
        en.length > 120 ||
        !['branch', 'department', 'project', 'other'].contains(type)) {
      throw StateError('native_cost_center_fields_require_review');
    }
    result.add({
      'id': _text(row, 'id'),
      'companyId': company,
      'code': code,
      'nameAr': ar,
      'nameEn': en,
      'type': type,
      'parentId': row['parent_id'],
      'active': _flag(row['is_active'], defaultValue: true),
      'createdBy': row['created_by'],
      'source': row,
    });
  }
  result.sort((a, b) => (a['id'] as String).compareTo(b['id'] as String));
  final byId = <String, Map<String, dynamic>>{}, codes = <String>{};
  for (final c in result) {
    if (byId.containsKey(c['id']) ||
        !codes.add('${c['companyId']}\u0000${c['code']}')) {
      throw StateError('native_cost_center_duplicate_requires_review');
    }
    byId[c['id'] as String] = c;
  }
  final roots = <String>[], children = <String, List<String>>{};
  for (final c in result) {
    final parent = c['parentId'];
    if (parent == null) {
      roots.add(c['id'] as String);
      continue;
    }
    final p = byId[parent];
    if (p == null ||
        p['id'] == c['id'] ||
        p['companyId'] != c['companyId'] ||
        p['active'] != true) {
      throw StateError('native_cost_center_parent_requires_review');
    }
    (children[parent] ??= <String>[]).add(c['id'] as String);
  }
  for (var i = 0; i < roots.length; i++) {
    roots.addAll(children[roots[i]] ?? const []);
  }
  if (roots.length != result.length) {
    throw StateError('native_cost_center_cycle_requires_review');
  }
  return result;
}

void _nativeCostCenterWarehouseLinks(
  List<Map<String, dynamic>> centers,
  List<Map<String, dynamic>> warehouses,
) {
  final byId = {for (final c in centers) c['id']: c};
  for (final w in warehouses) {
    if (w['costCenterId'] == null) continue;
    final c = byId[w['costCenterId']];
    if (c == null ||
        c['companyId'] != w['companyId'] ||
        c['type'] != 'branch' ||
        c['active'] != true) {
      throw StateError('native_cost_center_warehouse_requires_review');
    }
  }
}
