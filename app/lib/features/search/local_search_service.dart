import 'dart:convert';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import 'search_models.dart';
import 'search_registry.dart';

/// Local read-through index. Reuses normalization for unchanged entity versions.
/// Refreshing each query observes edits/deletes and scope changes without a second
/// mutable search table. No network, writes, sync mutations or posting occur here.
class LocalSearchService {
  LocalSearchService(
    this.database, {
    required this.company,
    required Set<String> allowedTopics,
    this.scope,
    this.canRead,
  }) : allowedTopics = Set.unmodifiable(allowedTopics);
  final LocalDatabase database;
  final String company;
  final String? scope;
  final bool Function(String)? canRead;
  final Set<String> allowedTopics;
  final Map<String, ({String stamp, SearchHit hit, String text})> _index = {};

  SearchPage search(SearchRequest request) {
    request.validate();
    if (request.company != company) throw StateError('search_company_mismatch');
    if (request.topic != null) {
      searchSpec(request.topic!);
      if (!allowedTopics.contains(request.topic) ||
          canRead?.call(request.topic!) == false) {
        throw StateError('search_forbidden');
      }
    }
    final specs = searchSpecs.where(
      (s) =>
          allowedTopics.contains(s.topic) &&
          canRead?.call(s.topic) != false &&
          (request.topic == null ? s.kind == null : s.topic == request.topic),
    );
    final words = normalizeSearch(request.text)
        .split(' ')
        .where((w) => w.isNotEmpty)
        .toList();
    final found = <({SearchHit hit, int rank})>[];
    final seen = <String>{};
    for (final spec in specs) {
      for (final type in spec.types) {
        for (final record in database.entityRecords(type)) {
          final key = '${spec.topic}:$type:${record['entity_id']}';
          if (record['deleted'] == 1) {
            _index.remove(key);
            continue;
          }
          final entityScope = LocalEntityStore.scopeOfId(
            '${record['entity_id']}',
          );
          if (entityScope != null && entityScope != scope) continue;
          final stamp = '${record['version']}:${record['updated_at_ms']}';
          var cached = _index[key];
          if (cached == null || cached.stamp != stamp) {
            final row = Map<String, dynamic>.from(
              jsonDecode(record['payload_json'] as String) as Map,
            );
            if ((row['company_id'] ?? row['_company']) != company) continue;
            if (row['deleted'] == true ||
                row['deleted'] == 1 ||
                row['is_deleted'] == true) {
              continue;
            }
            if (spec.activeOnly &&
                (row['is_active'] == false || row['is_active'] == 0)) {
              continue;
            }
            final kind = row['customer_type'] ?? row['kind'];
            if (spec.kind != null && kind != spec.kind) continue;
            if (spec.topic == 'suppliers' &&
                row['partner_type'] != null &&
                row['partner_type'] != 'supplier') {
              continue;
            }
            final values = <String, String>{
              for (final f in spec.fields)
                if (row[f] != null && row[f] is! Map && row[f] is! List)
                  f: '${row[f]}',
              if (row['category_id'] != null)
                'category_id': '${row['category_id']}',
            };
            final id = '${row['id'] ?? record['entity_id']}';
            final title = spec.fields
                .map((f) => values[f] ?? '')
                .firstWhere((v) => v.isNotEmpty, orElse: () => id);
            DateTime? at;
            for (final date in spec.dates) {
              at = row[date] is num
                  ? DateTime.fromMillisecondsSinceEpoch(
                      (row[date] as num).toInt(),
                      isUtc: true,
                    )
                  : DateTime.tryParse('${row[date] ?? ''}');
              if (at != null) break;
            }
            final hit = SearchHit(
              id: id,
              topic: spec.topic,
              title: title,
              subtitle: values.values
                  .where((v) => v != title)
                  .take(3)
                  .join(' · '),
              values: Map.unmodifiable(values),
              at: at,
            );
            cached = (
              stamp: stamp,
              hit: hit,
              text: normalizeSearch([id, ...values.values].join(' ')),
            );
            _index[key] = cached;
          }
          final hit = cached.hit;
          if (request.category != null &&
              hit.values['category_id'] != request.category) {
            continue;
          }
          if (request.from != null || request.to != null) {
            if (hit.at == null) {
              continue; // Undated data must not pass a date filter.
            }
            final day = searchDay(hit.at!.toUtc());
            if (request.from != null &&
                day.isBefore(searchDay(request.from!))) {
              continue;
            }
            if (request.to != null && day.isAfter(searchDay(request.to!))) {
              continue;
            }
          }
          if (!words.every(cached.text.contains)) continue;
          final dedup = '${hit.topic}:${hit.id}';
          if (!seen.add(dedup)) continue;
          final name = normalizeSearch(hit.title),
              query = normalizeSearch(request.text);
          found.add((
            hit: hit,
            rank: name == query
                ? 0
                : name.startsWith(query)
                ? 1
                : 2,
          ));
        }
      }
    }
    found.sort((a, b) {
      var cmp = a.rank.compareTo(b.rank);
      if (cmp == 0) cmp = a.hit.title.compareTo(b.hit.title);
      if (cmp == 0) {
        cmp = '${a.hit.topic}:${a.hit.id}'.compareTo(
          '${b.hit.topic}:${b.hit.id}',
        );
      }
      return cmp;
    });
    return SearchPage(
      found.skip(request.offset).take(request.limit).map((e) => e.hit).toList(),
      found.length,
    );
  }
}
