import 'dart:convert';

import '../../core/database/local_entity_store.dart';

/// Read-only compatibility view. No row is migrated, copied or deleted.
/// Local addresses belong to one account/company, not a stock warehouse.
class LocalAddressBookEntry {
  const LocalAddressBookEntry(this.scope, this.payload);
  final String scope;
  final Map<String, dynamic> payload;
}

String localAddressBookScope(String actor, String company) =>
    'address-book-v1:${jsonEncode([actor, company])}';

List<LocalAddressBookEntry> localAddressBookView(
  Iterable<Map<String, dynamic>> records, {
  required String actor,
  required String company,
}) {
  if (actor.trim().isEmpty || company.trim().isEmpty) return const [];
  final canonical = localAddressBookScope(actor, company);
  final legacyAllowed = !actor.contains(';') && !company.contains(';');
  final legacyPrefix = 'account=$actor;company=$company;warehouse=';
  final entries = <String, List<(bool, bool, LocalAddressBookEntry)>>{};
  for (final record in records) {
    final key = record['entity_id'];
    if (key is! String) continue;
    final scope = LocalEntityStore.scopeOfId(key);
    final isCanonical = scope == canonical;
    if (scope == null ||
        (!isCanonical && !(legacyAllowed && scope.startsWith(legacyPrefix)))) {
      continue;
    }
    try {
      final value = jsonDecode(record['payload_json'] as String);
      if (value is! Map<String, dynamic>) continue;
      final id = value['id'];
      if (id is! String ||
          id.isEmpty ||
          value['owner_account_id'] != actor ||
          (value['company_id'] != null && value['company_id'] != company) ||
          LocalEntityStore.scopedId(scope, id) != key) {
        continue;
      }
      entries.putIfAbsent(id, () => []).add((
        isCanonical,
        record['deleted'] == 1 || record['deleted'] == true,
        LocalAddressBookEntry(scope, Map.unmodifiable(value)),
      ));
    } on FormatException {
      continue;
    } on TypeError {
      continue;
    }
  }
  final result = <LocalAddressBookEntry>[];
  for (final candidates in entries.values) {
    final canonicalRows = candidates.where((e) => e.$1).toList();
    final selected = canonicalRows.isEmpty ? candidates : canonicalRows;
    // Ambiguous legacy duplicates must be reviewed, never guessed/merged.
    if (selected.length == 1 && !selected.single.$2) {
      result.add(selected.single.$3);
    }
  }
  return List.unmodifiable(result);
}
