import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/database/local_database.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../../core/widgets/header_tools.dart';
import '../../core/formatting/financial_numbers.dart';
import 'carrier_commission.dart';
import 'local_partner_service.dart';
import 'local_partner_editor.dart';
import 'package:app/core/widgets/status_snack.dart';

class LocalPartnersScreen extends ConsumerStatefulWidget {
  const LocalPartnersScreen({this.kind = 'carrier', super.key});
  final String kind;
  @override
  ConsumerState<LocalPartnersScreen> createState() =>
      _LocalPartnersScreenState();
}

class _LocalPartnersScreenState extends ConsumerState<LocalPartnersScreen> {
  bool busy = false;
  String query = '';
  Future<void> work(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) {
        showAutoSnack(context, 'تعذر إكمال الإجراء؛ راجع الصلاحيات والسياق والحسابات. لم يُنشأ أي دفع.',);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(sessionProvider);
    ref.watch(localDatabaseProvider);
    final company = ref.watch(selectedCompanyProvider);
    final service = ref.watch(localPartnerServiceProvider);
    final carrier = widget.kind == 'carrier';
    final title = carrier
        ? 'شركات الشحن والتوصيل'
        : 'الشركاء ومصادر التوريد المحلية';
    if (company == null || !service.allowed(company, widget.kind)) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: const Center(
          child: Text(
            'هذه الإدارة للشركة المحلية وبصلاحيات مخولة فقط. لا توجد مزامنة سحابية تلقائية.',
          ),
        ),
      );
    }
    final rows = service
        .list(company, widget.kind)
        .where(
          (r) => '${r['name']} ${r['area']} ${r['reference']}'
              .toLowerCase()
              .contains(query.toLowerCase()),
        )
        .toList();
    return Scaffold(
      appBar: AppBar(title: Text(title), actions: const [HeaderTools()]),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            carrier
                ? 'شركات التوصيل داخل الشركة الحالية.'
                : 'مصادر التوريد المحلية.',
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                onPressed: busy
                    ? null
                    : () => work(() async {
                        await showLocalPartnerEditor(
                          context,
                          ref,
                          company,
                          widget.kind,
                          null,
                        );
                      }),
                icon: const Icon(Icons.add),
                label: Text(carrier ? 'إضافة شركة توصيل' : 'إضافة مصدر محلي'),
              ),
              if (carrier)
                OutlinedButton(
                  onPressed: busy
                      ? null
                      : () =>
                            work(() => service.prepareCarrierAccounts(company)),
                  child: const Text('تهيئة حسابي شركة توصيل رقم 1 و2'),
                ),
              // أُزيل اختصار دليل الحسابات من هنا بطلب المالك:
              // موضع خاطئ يُضغط بالخطأ. الدليل من شاشة الحسابات فقط.
              if (carrier)
                OutlinedButton(
                  onPressed: () => context.push('/admin/delivery-categories'),
                  child: const Text('فئات وأسعار التوصيل للعملاء'),
                ),
            ],
          ),
          if (busy) const LinearProgressIndicator(),
          TextField(
            decoration: const InputDecoration(
              labelText: 'ابحث بالاسم أو المنطقة أو المرجع',
            ),
            onChanged: (v) => setState(() => query = v),
          ),
          if (rows.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'لا توجد سجلات مطابقة؛ يمكن الإضافة محليًا من الزر أعلاه.',
              ),
            ),
          for (final row in rows)
            Card(
              child: ListTile(
                leading: Icon(
                  carrier
                      ? Icons.local_shipping_outlined
                      : Icons.handshake_outlined,
                ),
                title: Text(
                  '${row['name']} ${row['active'] == true ? '' : '— مؤرشف'}',
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('النطاق: ${row['area']} · المسار: ${row['route']}'),
                    if ('${row['phone']}'.isNotEmpty)
                      Text('التواصل: ${row['phone']}'),
                    if (!carrier)
                      Text(
                        'المرجع: ${row['reference']} · SKU: ${row['catalog_sku']}',
                      ),
                    if (carrier)
                      Text(
                        'الحساب: ${row['ledger_code']} · العملة: ${row['currency']} · إصدار الاتفاق: ${row['revision']}',
                      ),
                    if (carrier)
                      Text(
                        'ثابت: ${row['flat_minor']} وحدة صغرى + ${FinancialNumbers.formatMinor(row['rate_bps'] as int, 2)}% · الأساس: ${row['basis'] == 'products'
                            ? 'صافي المنتجات'
                            : row['basis'] == 'delivery'
                            ? 'صافي التوصيل'
                            : 'ثابت فقط'}',
                      ),
                    if (carrier) ..._accruals(service, company, row),
                  ],
                ),
                trailing: PopupMenuButton<String>(
                  enabled: !busy,
                  onSelected: (v) => work(() async {
                    if (v == 'edit') {
                      await showLocalPartnerEditor(
                        context,
                        ref,
                        company,
                        widget.kind,
                        row,
                      );
                    } else {
                      await service.archive(
                        company,
                        widget.kind,
                        '${row['id']}',
                      );
                    }
                  }),
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'edit', child: Text('تعديل')),
                    PopupMenuItem(
                      value: 'archive',
                      child: Text(
                        row['active'] == true
                            ? 'أرشفة دون حذف'
                            : 'إعادة التفعيل',
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _accruals(
    LocalPartnerService service,
    String company,
    Map<String, dynamic> row,
  ) {
    final rows = service.store
        .list(CarrierCommission.settlementType)
        .where(
          (r) => r['company_id'] == company && r['partner_id'] == row['id'],
        )
        .toList();
    return [
      Text('عدد الاستحقاقات المرحلة: ${rows.length} — لا تعني دفعًا نقديًا'),
      for (final r in rows)
        Text(
          'طلب ${r['order_id']} · ${r['amount_minor']} ${r['currency']} · ${r['journal_id'] ?? 'عمولة صفر'}',
        ),
    ];
  }
}
