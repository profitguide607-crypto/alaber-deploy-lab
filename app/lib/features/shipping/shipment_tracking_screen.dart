import '../../core/widgets/header_tools.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/routing/app_preferences.dart';
import 'delivery_categories.dart';
import 'shipping.dart';

/// Delivery control: quote methods for a basket, issue a label, advance the
/// shipment and show the customer timeline.
class ShipmentTrackingScreen extends ConsumerStatefulWidget {
  const ShipmentTrackingScreen({
    super.key,
    this.methods = const <DeliveryMethod>[],
    this.shipment,
    this.showCategoryManagement = false,
  });

  final List<DeliveryMethod> methods;
  final Shipment? shipment;
  final bool showCategoryManagement;

  @override
  ConsumerState<ShipmentTrackingScreen> createState() =>
      _ShipmentTrackingScreenState();
}

class _ShipmentTrackingScreenState
    extends ConsumerState<ShipmentTrackingScreen> {
  String? _categoryFilter;

  late final TextEditingController _tracking = TextEditingController(
    text: widget.shipment?.trackingNo ?? '',
  );
  late final Shipment? _shipment = widget.shipment;

  @override
  void dispose() {
    _tracking.dispose();
    super.dispose();
  }

  /// فئات التوصيل من البيانات المحلية (قابلة للتعديل من شاشتها) وتُعرض كفلتر.
  Widget _deliveryCategoriesSection() {
    final db = ref.watch(localDatabaseProvider).asData?.value;
    final company = ref.watch(selectedCompanyProvider);
    if (db == null || company == null) return const SizedBox.shrink();
    final store = LocalEntityStore(db);
    final all = DeliveryCategories.list(store, company);
    if (all.isEmpty) return const SizedBox.shrink();
    final rows = _categoryFilter == null
        ? all
        : all.where((c) => c.id == _categoryFilter).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                'فئات التوصيل',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            TextButton.icon(
              onPressed: () => context.push('/admin/delivery-categories'),
              icon: const Icon(Icons.tune, size: 18),
              label: const Text('تعديل الفئات'),
            ),
          ],
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: <Widget>[
              ChoiceChip(
                label: const Text('الكل'),
                selected: _categoryFilter == null,
                onSelected: (_) => setState(() => _categoryFilter = null),
              ),
              for (final category in all) ...<Widget>[
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text(
                    '${category.nameAr} · ${category.feeMinor} ${category.currency}',
                  ),
                  selected: _categoryFilter == category.id,
                  onSelected: (_) =>
                      setState(() => _categoryFilter = category.id),
                ),
              ],
            ],
          ),
        ),
        if (rows.length == 1)
          Card(
            child: ListTile(
              leading: const Icon(Icons.route_outlined),
              title: Text(rows.single.nameAr),
              subtitle: Text(
                'مبلغ التوصيل: ${rows.single.feeMinor} ${rows.single.currency}',
              ),
            ),
          ),
        const Divider(height: 32),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Shipment? s = _shipment;

    return Scaffold(
      appBar: AppBar(
        actions: const [HeaderTools()],
        title: const Text('الشحن والتوصيل'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          if (widget.showCategoryManagement) _deliveryCategoriesSection(),
          if (widget.methods.isNotEmpty) ...<Widget>[
            Text('طرق التوصيل المتاحة', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            for (final DeliveryMethod m in widget.methods)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.local_shipping_outlined),
                  title: Text(m.name),
                  subtitle: Text(
                    '${deliveryKindLabelAr[m.kind]} • ${m.etaLabel}'
                    '${m.codSupported ? ' • دفع عند الاستلام' : ''}',
                  ),
                  trailing: Text(
                    '${(m.feeMinor / 100).toStringAsFixed(2)} ر.س',
                  ),
                ),
              ),
            const Divider(height: 32),
          ],
          if (s == null)
            const Card(
              child: ListTile(
                leading: Icon(Icons.info_outline),
                title: Text('لا توجد شحنة مفتوحة'),
                subtitle: Text('أنشئ شحنة من الطلب ثم أصدر بوليصة الشحن.'),
              ),
            )
          else ...<Widget>[
            Text('حالة الشحنة', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Card(
              child: ListTile(
                leading: const Icon(Icons.inventory_2_outlined),
                title: Text(shipmentStatusLabelAr[s.status]!),
                subtitle: Text(
                  'طلب ${s.orderId} • ${s.carrier.isEmpty ? 'بدون ناقل' : s.carrier}',
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _tracking,
              decoration: const InputDecoration(
                labelText: 'رقم التتبع',
                border: OutlineInputBorder(),
              ),
              onChanged: (String v) => setState(() => s.trackingNo = v),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: ShipmentStatus.values
                  .map(
                    (ShipmentStatus next) => ActionChip(
                      label: Text(shipmentStatusLabelAr[next]!),
                      onPressed: Shipment.canTransition(s.status, next)
                          ? () => setState(() => s.advance(next))
                          : null,
                    ),
                  )
                  .toList(growable: false),
            ),
            const Divider(height: 32),
            Text('سجل التتبع', style: theme.textTheme.titleSmall),
            const SizedBox(height: 6),
            if (s.timeline.isEmpty)
              const Text('لا توجد أحداث بعد')
            else
              for (final ShipmentEvent e in s.timeline)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.circle, size: 10),
                  title: Text(shipmentStatusLabelAr[e.status]!),
                  subtitle: Text(
                    '${e.at.toLocal().toString().substring(0, 16)}'
                    '${e.note.isEmpty ? '' : ' • ${e.note}'}',
                  ),
                ),
          ],
        ],
      ),
    );
  }
}
