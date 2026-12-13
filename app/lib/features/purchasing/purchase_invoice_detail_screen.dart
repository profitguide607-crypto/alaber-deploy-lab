import '../../core/widgets/header_tools.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/session/session_providers.dart';

import '../../core/routing/app_preferences.dart';
import 'purchasing_repository.dart';
import 'purchase_monetary_panel.dart';
import '../orders/invoice_download_actions.dart';
import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/printing/snapshot_document_action.dart';
import '../../core/printing/record_print_projection.dart';

class PurchaseInvoiceDetailScreen extends ConsumerWidget {
  const PurchaseInvoiceDetailScreen({required this.orderId, super.key});
  final String orderId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final companyId = ref.watch(selectedCompanyProvider);
    if (companyId == null) {
      return const Scaffold(body: Center(child: Text('اختر الشركة أولاً')));
    }
    final invoice = ref.watch(
      purchaseOrderDetailProvider('$companyId:$orderId'),
    );
    return Scaffold(
      appBar: AppBar(
        actions: const [HeaderTools()],
        title: const Text('تفاصيل فاتورة المشتريات'),
      ),
      body: invoice.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => const Center(
          child: Text(
            'تعذر تحميل الفاتورة. تحقق من الصلاحيات والاتصال ثم أعد المحاولة.',
          ),
        ),
        data: (row) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: ListTile(
                title: Text('${row['order_number'] ?? row['id'] ?? ''}'),
                subtitle: Text(
                  '${row['supplier_name'] ?? row['supplier_partner_id'] ?? ''}\n${row['status'] ?? ''} · ${row['currency'] ?? ''}',
                ),
                isThreeLine: true,
              ),
            ),
            if (row['local_invoice'] != true &&
                row['local_pending'] != true &&
                row['status'] != 'pending_sync' &&
                (ref
                            .watch(sessionProvider)
                            .asData
                            ?.value
                            ?.hasPermissionFor(companyId, 'purchasing:write') ==
                        true ||
                    ref
                            .watch(sessionProvider)
                            .asData
                            ?.value
                            ?.hasPermissionFor(
                              companyId,
                              'marketplace:approve',
                            ) ==
                        true))
              InvoiceDownloadActions(
                companyId: companyId,
                invoiceId: orderId,
                isPurchase: true,
              ),
            if (row['local_invoice'] == true)
              SnapshotDocumentAction(
                companyId: companyId,
                documentId: orderId,
                label: 'معاينة فاتورة المشتريات',
                canRead: (r) =>
                    r.read(selectedCompanyProvider) == companyId &&
                    r
                            .read(sessionProvider)
                            .asData
                            ?.value
                            ?.hasPermissionFor(companyId, 'purchasing:write') ==
                        true,
                snapshot: (r) => RecordPrintProjection(
                  LocalEntityStore(r.read(localDatabaseProvider).requireValue),
                  companyId,
                ).purchase(orderId),
              ),
            if (row['local_invoice'] == true &&
                ref
                        .watch(sessionProvider)
                        .asData
                        ?.value
                        ?.hasPermissionFor(companyId, 'purchasing:write') ==
                    true)
              FilledButton.icon(
                onPressed: () => context.push(
                  '/admin/purchasing/returns/${Uri.encodeComponent(orderId)}',
                ),
                icon: const Icon(Icons.assignment_return),
                label: const Text('مردود مرتبط بهذه الفاتورة'),
              ),
            if (row['local_invoice'] == true)
              Text(
                'القيد: ${row['journal_id']} · ${row['functional_currency']}\n'
                'إجمالي المستند: ${row['total_minor']} ${row['currency']}\n'
                'المردودات: ${(row['returns'] as List? ?? []).length} · '
                'العقد: ${row['posting_contract'] ?? 'تاريخي يحتاج مراجعة'}',
              ),
            if (row['local_invoice'] == true && row['cost_adjustments'] is Map)
              Text(
                'فروق التكلفة: ${(row['cost_adjustments'] as Map)['inventory_variance_minor'] ?? 0} · '
                'فروق تخصيص/تحويل المكونات: ${(row['cost_adjustments'] as Map)['rounding_minor'] ?? 0} '
                '${row['functional_currency']}',
              ),
            for (final returned
                in (row['returns'] as List? ?? []).whereType<Map>())
              ListTile(
                title: Text('مردود ${returned['id']}'),
                subtitle: Text(
                  'قيد ${returned['journal_id']} · '
                  'أساس المورد ${returned['total_base_minor']} ${returned['functional_currency']}\n'
                  'الفروق: ${returned['cost_adjustments'] ?? 'صيغة تاريخية دون إعادة كتابة'}',
                ),
              ),
            for (final returned
                in (row['returns'] as List? ?? []).whereType<Map>())
              if (row['local_invoice'] == true)
                SnapshotDocumentAction(
                  companyId: companyId,
                  documentId: '${returned['id']}',
                  label: 'معاينة مردود المشتريات',
                  canRead: (r) =>
                      r.read(selectedCompanyProvider) == companyId &&
                      r
                              .read(sessionProvider)
                              .asData
                              ?.value
                              ?.hasPermissionFor(
                                companyId,
                                'purchasing:write',
                              ) ==
                          true,
                  snapshot: (r) => RecordPrintProjection(
                    LocalEntityStore(
                      r.read(localDatabaseProvider).requireValue,
                    ),
                    companyId,
                  ).purchase('${returned['id']}', returned: true),
                ),
            if (row['local_invoice'] == true && row['cash'] == false)
              PurchaseMonetaryPanel(
                key: ValueKey('$companyId:$orderId'),
                company: companyId,
                invoiceId: orderId,
              ),
            const SizedBox(height: 12),
            Text('الأصناف', style: Theme.of(context).textTheme.titleLarge),
            for (final line
                in (row['lines'] as List? ?? const []).whereType<Map>())
              Card(
                child: ListTile(
                  title: Text('${line['variant_id'] ?? ''}'),
                  subtitle: Text(
                    'الكمية: ${line['quantity'] ?? 0} · سعر الوحدة: ${line['unit_cost_minor'] ?? 0}',
                  ),
                  trailing: Text(
                    '${line['net_minor'] ?? ((line['quantity'] as num? ?? 0) * (line['unit_cost_minor'] as num? ?? 0))}',
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Text('الاستلامات', style: Theme.of(context).textTheme.titleLarge),
            for (final receipt
                in (row['receipts'] as List? ?? const []).whereType<Map>())
              ListTile(
                leading: const Icon(Icons.inventory_2_outlined),
                title: Text(
                  '${receipt['receipt_number'] ?? receipt['reference'] ?? ''}',
                ),
                subtitle: Text(
                  '${receipt['variant_id'] ?? ''} · ${receipt['received_quantity'] ?? 0}',
                ),
              ),
            const SizedBox(height: 12),
            Text('الاعتمادات', style: Theme.of(context).textTheme.titleLarge),
            for (final approval
                in (row['approvals'] as List? ?? const []).whereType<Map>())
              ListTile(
                leading: const Icon(Icons.verified_outlined),
                title: Text('${approval['status'] ?? ''}'),
                subtitle: Text('${approval['submitted_at'] ?? ''}'),
              ),
            const SizedBox(height: 12),
            Text(
              'الإجمالي: ${row['subtotal_minor'] ?? 0} ${row['currency'] ?? ''}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ],
        ),
      ),
    );
  }
}
