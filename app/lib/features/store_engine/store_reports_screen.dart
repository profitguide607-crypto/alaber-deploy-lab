import '../../core/widgets/header_tools.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/routing/app_preferences.dart';
import 'store_engine.dart';

final storeEngineProvider = FutureProvider<StoreEngine>((ref) async {
  final database = await ref.watch(localDatabaseProvider.future);
  return StoreEngine(LocalEntityStore(database));
});

/// تقارير الإدارة: زيارات، مشاهدات، أفضل المنتجات، مبيعات، تحويل.
/// تُقرأ من نفس القاعدة المحلية — تُملأ تلقائياً مع الاستخدام الفعلي.
class StoreReportsScreen extends ConsumerWidget {
  const StoreReportsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final companyId = ref.watch(selectedCompanyProvider);
    final engine = ref.watch(storeEngineProvider);
    return Scaffold(
      appBar: AppBar(
        actions: const [HeaderTools()],
        title: const Text('تقارير المتجر'),
      ),
      body: engine.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object e, _) => Center(child: Text('تعذّر التحميل: $e')),
        data: (StoreEngine e) {
          if (companyId == null) {
            return const Center(
              child: Text('لا توجد شركة محددة'),
            );
          }
          final warehouseId = e.catalog
              .warehouses(companyId: companyId)
              .first['id']
              .toString();
          final Map<String, dynamic> r = e.reports(companyId: companyId);
          final Map<String, int> top = (r['topViewed'] as Map)
              .cast<String, int>();
          return ListView(
            padding: const EdgeInsets.all(12),
            children: <Widget>[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  _metric(context, 'زيارات', '${r['visitsTotal']}'),
                  _metric(context, 'زيارات اليوم', '${r['visitsToday']}'),
                  _metric(context, 'زوّار مسجّلون', '${r['uniqueVisitors']}'),
                  _metric(context, 'مشاهدات منتجات', '${r['viewsTotal']}'),
                  _metric(context, 'طلبات', '${r['orders']}'),
                  _metric(context, 'مبيعات', '${r['salesTotal']} ر.ي'),
                  _metric(
                    context,
                    'معدل التحويل',
                    '${((r['conversionBp'] as int) / 100).toStringAsFixed(2)}%',
                  ),
                  _metric(context, 'عملاء', '${r['customers']}'),
                ],
              ),
              const SizedBox(height: 16),
              const Text(
                'الأكثر مشاهدة',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              if (top.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(8),
                  child: Text(
                    'لا مشاهدات مسجّلة بعد — تُسجَّل مع أول زيارة للمتجر',
                  ),
                ),
              for (final MapEntry<String, int> e2 in top.entries)
                ListTile(
                  dense: true,
                  title: Text(e2.key),
                  trailing: Text('${e2.value} مشاهدة'),
                ),
              const SizedBox(height: 12),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.inventory_2_outlined),
                title: Text('مستودع: $warehouseId'),
                subtitle: Text(
                  'منتجات ${(r['catalog'] as Map)['total']} · '
                  'منشورة ${(r['catalog'] as Map)['published']} · '
                  'نفدت ${(r['catalog'] as Map)['outOfStock']}',
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _metric(BuildContext context, String label, String value) => Container(
    width: 150,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      border: Border.all(color: Theme.of(context).dividerColor),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          value,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
        ),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    ),
  );
}
