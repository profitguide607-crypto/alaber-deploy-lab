import '../../core/database/local_entity_store.dart';

/// إحصاءات المتجر داخل القاعدة المحلية نفسها (نوع `store_stat`)،
/// مفتاح كل سطر يجمع اليوم مع النوع فلا تنمو السجلات بلا حد.
class StoreAnalytics {
  StoreAnalytics(this.store);

  final LocalEntityStore store;

  static const String statType = 'store_stat';

  static String dayKey(DateTime at) =>
      '${at.year}-${at.month.toString().padLeft(2, '0')}-${at.day.toString().padLeft(2, '0')}';

  void _bump(String id, String kind, String day) {
    final Map<String, dynamic>? current = store.get(statType, id);
    final int count = (current?['count'] as num?)?.toInt() ?? 0;
    store.put(
      type: statType,
      id: id,
      payload: <String, dynamic>{
        'id': id,
        'kind': kind,
        'day': day,
        'count': count + 1,
      },
      version: count + 2,
    );
  }

  /// زيارة واحدة للمتجر (تُسجَّل مرة لكل فتح للمتجر).
  void recordVisit({DateTime? at, String? customerId}) {
    final DateTime when = at ?? DateTime.now();
    _bump('visit:${dayKey(when)}', 'visit', dayKey(when));
    if (customerId != null && customerId.isNotEmpty) {
      _bump('visitor:$customerId', 'visitor', dayKey(when));
    }
  }

  /// مشاهدة منتج: تفصيلية لكل منتج ولكل يوم.
  void recordProductView(String productId, {DateTime? at}) {
    final DateTime when = at ?? DateTime.now();
    _bump('view:$productId:${dayKey(when)}', 'view', dayKey(when));
    _bump('view:$productId', 'view_total', 'all');
  }

  int _countWhere(bool Function(Map<String, dynamic>) test) => store
      .list(statType)
      .where(test)
      .fold(0, (int sum, Map<String, dynamic> r) => sum + ((r['count'] as num?)?.toInt() ?? 0));

  int get visitsTotal => _countWhere((r) => r['kind'] == 'visit');
  int visitsOn(DateTime at) =>
      _countWhere((r) => r['kind'] == 'visit' && r['day'] == dayKey(at));
  int get uniqueVisitors => _countWhere((r) => r['kind'] == 'visitor');
  int viewsOf(String productId) => _countWhere((r) => r['id'] == 'view:$productId');
  int get viewsTotal => _countWhere((r) => r['kind'] == 'view');

  List<MapEntry<String, int>> topViewed({int limit = 10}) {
    final Map<String, int> totals = <String, int>{};
    for (final Map<String, dynamic> row in store.list(statType)) {
      if (row['kind'] != 'view_total') continue;
      final String id = row['id'].toString(); // view:<productId>
      final String productId = id.substring('view:'.length);
      totals[productId] = (row['count'] as num?)?.toInt() ?? 0;
    }
    final List<MapEntry<String, int>> sorted = totals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return sorted.take(limit).toList(growable: false);
  }

  Map<String, dynamic> report({required int orders, required int salesTotal, required int customers}) {
    final List<MapEntry<String, int>> top = topViewed(limit: 5);
    return <String, dynamic>{
      'visitsTotal': visitsTotal,
      'visitsToday': visitsOn(DateTime.now()),
      'uniqueVisitors': uniqueVisitors,
      'viewsTotal': viewsTotal,
      'topViewed': <String, int>{for (final MapEntry<String, int> e in top) e.key: e.value},
      'orders': orders,
      'salesTotal': salesTotal,
      'customers': customers,
      'conversionBp': visitsTotal == 0 ? 0 : (orders * 10000) ~/ visitsTotal,
    };
  }
}
