import '../../../core/database/local_entity_store.dart';
import '../domain/assistant_contracts.dart';
import '../domain/assistant_settings.dart';

/// Fresh read per query, no durable index and no first-1000 cutoff. Retains only
/// the best five projections while scanning; authorization is verified again.
List<AssistantRecord> assistantProducts(
  LocalEntityStore store,
  AssistantScope scope,
  String query,
  bool enabled,
  AssistantScopeGuard current,
) {
  if (!enabled ||
      !current(scope) ||
      scope.warehouse == null ||
      !scope.permissions.contains('catalog:read')) {
    return const [];
  }
  if (store.get('warehouse', scope.warehouse!)?['company_id'] !=
      scope.company) {
    return const [];
  }
  final best = <({AssistantRecord record, int score})>[];
  final skuQuery = RegExp(r'\b[A-Za-z]+[-_][A-Za-z0-9]+[-_]\d+\b')
      .firstMatch(query)
      ?.group(0);
  for (final row in store.list('product')) {
    if (row['company_id'] != scope.company ||
        row['warehouse_id'] != scope.warehouse ||
        row['published'] != true ||
        row['state'] != 'published') {
      continue;
    }
    final sku = '${row['sku'] ?? ''}';
    if (skuQuery != null &&
        normalizeAssistantSearch(skuQuery) != normalizeAssistantSearch(sku)) {
      continue;
    }
    final title = '${row['name_ar'] ?? row['name_en'] ?? ''}';
    final description = '${row['description_ar'] ?? row['description'] ?? ''}';
    final score = assistantSearchScore(query, '$sku $title', description);
    if (score <= 0) continue;
    final currency = '${row['currency'] ?? ''}';
    final unit = store.get('currency', currency)?['minor_unit'];
    final price = row['price_minor'];
    var label = 'السعر: راجع بطاقة المنتج.';
    if (unit is int &&
        unit >= 0 &&
        unit <= 4 &&
        price is int &&
        price >= 0 &&
        price <= 9007199254740991) {
      final raw = price.toString().padLeft(unit + 1, '0');
      final amount = unit == 0
          ? raw
          : '${raw.substring(0, raw.length - unit)}.${raw.substring(raw.length - unit)}';
      label =
          'السعر المسجل: $amount $currency؛ راجع بطاقة المنتج للتخفيض والتوفر.';
    }
    best.add((
      record: AssistantRecord(
        id: 'product:${row['id']}',
        company: scope.company,
        warehouse: scope.warehouse,
        kind: AssistantRecordKind.product,
        published: true,
        title: title,
        text: '$sku\n$description\n$label',
      ),
      score: score,
    ));
    best.sort((a, b) {
      final rank = b.score.compareTo(a.score);
      return rank != 0 ? rank : a.record.id.compareTo(b.record.id);
    });
    if (best.length > 5) best.removeLast();
  }
  return current(scope) ? [for (final row in best) row.record] : const [];
}
