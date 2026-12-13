import 'package:flutter/services.dart';

import 'aftercare_settlement_repository.dart';
import '../cart/commerce_repository.dart';
import '../catalog/catalog_repository.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/formatting/financial_numbers.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../../core/theme/brand_components.dart';
import '../accounting/local_sales_accounting.dart';
import '../accounting/sales_return_inspection.dart';
import 'order_routing.dart';
import 'sales_aftercare.dart';
import '../../core/printing/snapshot_document_action.dart';
import '../../core/printing/record_print_projection.dart';

part 'sales_aftercare_settlement_ui.dart';
part 'sales_return_inspection_ui.dart';

/// Local-only UI over the existing invoice/stock/journal services. Never a
/// parallel invoice ledger, automatic timer or claim of online synchronization.
class SalesAftercarePanel extends ConsumerStatefulWidget {
  const SalesAftercarePanel({super.key, required this.orderId});
  final String orderId;
  @override
  ConsumerState<SalesAftercarePanel> createState() =>
      _SalesAftercarePanelState();
}

class _SalesAftercarePanelState extends ConsumerState<SalesAftercarePanel> {
  final _reason = TextEditingController();
  final _delay = TextEditingController();
  final _quantities = <String, TextEditingController>{};
  String? _guarantor;
  bool _busy = false, _override = false, _delivery = false;
  String _message = '';
  String _requestKey = 'return-${DateTime.now().microsecondsSinceEpoch}';
  @override
  void dispose() {
    _reason.dispose();
    _delay.dispose();
    for (final c in _quantities.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _run(Future<Object?> Function(SalesAftercare) action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = '';
    });
    try {
      await action(ref.read(salesAftercareProvider));
      ref.invalidate(aftercareSummaryProvider);
      ref.invalidate(orderDetailProvider(widget.orderId));
      ref.invalidate(ordersProvider);
      ref.invalidate(productsProvider);
      if (mounted) {
        setState(() => _message = 'تم تسجيل العملية بنجاح');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _message = _error(e));
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  String _error(Object error) {
    final code = error is StateError ? error.message.toString() : '';
    return switch (code) {
      'permission_denied' => 'لا تملك صلاحية هذه العملية',
      'sales_return_inspection_required' =>
        'صنّف جميع أصناف المرتجع قبل الاستلام والترحيل',
      'sales_return_inspection_note_required' =>
        'دوّن نتيجة الفحص من 5 إلى 500 حرف',
      'sales_return_disposition_requires_approved_path' => 'التالف والمحجوز لا يعودان للمخزون القابل للبيع؛ يلزم مسار معالجة معتمد',
      'cod_custody_not_due' => 'لم تنقض مهلة العهدة؛ يلزم قرار إدارة وسبب موثق',
      'assigned_guarantor_required' => 'اختر المحصل أو الموصل المعيّن للطلب',
      'sales_return_exceeds_invoiced' =>
        'الكمية تتجاوز المتاح بعد المرتجعات السابقة والمعلقة',
      'delivery_refund_requires_full_return' =>
        'استرداد التوصيل متاح مع المرتجع الكامل فقط',
      'sales_return_input_invalid' =>
        'أدخل كمية صحيحة وسببًا لا يقل عن خمسة أحرف',
      'cod_policy_invalid' =>
        'المهلة يجب أن تكون عددًا صحيحًا من 0 إلى 720 ساعة',
      'invoice_on_hold_or_void' ||
      'invoice_on_hold' => 'الفاتورة معلقة أو ملغاة',
      'sales_return_pending_review' => 'استكمل استلام المرتجع المعلّق أو رفضه قبل إنشاء مرتجع جديد؛ لحماية توزيع الضريبة ومنع التكرار.',
      'sales_return_receipt_order_required' =>
        'استلم المرتجعات السابقة في المستودع قبل رد التوصيل',
      _ => 'تعذر التنفيذ؛ تحقق من حالة الطلب والصلاحيات والحسابات والعملة',
    };
  }

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(localDatabaseProvider).asData?.value;
    final company = ref.watch(selectedCompanyProvider);
    final user = ref.watch(sessionProvider).asData?.value;
    if (db == null || company == null || user == null) {
      return const Text('اختر شركة وسجّل الدخول أولًا');
    }
    final store = LocalEntityStore(db);
    final companyRow = store.get('company', company);
    if (companyRow?['local_only'] != true && companyRow?['local_only'] != 1) {
      return _settlement(company);
    }
    final bill = LocalSalesAccounting(store).invoice(company, widget.orderId);
    if (bill == null) {
      return const Text('لا توجد فاتورة لهذا الطلب');
    }
    final order = OrderRouting.resolve(store, company, widget.orderId).row;
    final rows = store
        .list('sales_return')
        .where(
          (r) => r['company_id'] == company && r['order_id'] == widget.orderId,
        )
        .toList();
    final currency = '${bill['currency']}';
    final digits =
        (store.get('currency', currency)?['minor_unit'] as num?)?.toInt() ??
        (currency == 'YER' ? 0 : 2);
    String money(Object? n) =>
        '${FinancialNumbers.formatMinor((n as num?)?.toInt() ?? 0, digits)} $currency';
    final roles = {
      '${order[OrderRouting.collectorKey] ?? ''}',
      '${order[OrderRouting.driverKey] ?? ''}',
    }..remove('');
    final accounts = store
        .list('ledger_account')
        .where(
          (r) =>
              (r['_company'] ?? r['company_id']) == company &&
              roles.contains(r['role']),
        )
        .toList();
    bool can(String p) =>
        user.isActive && !user.isGuest && user.hasPermissionFor(company, p);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'الفاتورة: ${bill['invoice_number']} • ${money(bill['balance_minor'])}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const Text(
          'العهدة إعادة تصنيف مديونية وليست إثبات استلام نقد. لا يوجد صرف تلقائي أو مزامنة سحابية لهذه الدورة.',
        ),
        if (_message.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(_message, key: const ValueKey('aftercare-message')),
          ),
        if (can('accounting:write') &&
            order['payment_method'] == 'cod' &&
            order['status'] == 'delivered') ...[
          const Divider(),
          const BrandSectionTitle('ضمان وعهدة التحصيل'),
          DropdownButtonFormField<String>(
            key: const ValueKey('aftercare-guarantor'),
            initialValue: _guarantor,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'الشخص الضامن المعيّن للطلب',
            ),
            items: [
              for (final a in accounts)
                DropdownMenuItem(
                  value: '${a['role']}',
                  child: Text('${a['name_ar']}'),
                ),
            ],
            onChanged: _busy ? null : (v) => setState(() => _guarantor = v),
          ),
          Text('المهلة المعتمدة: ${companyRow?['cod_delay_hours'] ?? 24} ساعة'),
          if (can('companies:manage'))
            CheckboxListTile(
              value: _override,
              title: const Text('قرار إدارة قبل انتهاء المهلة'),
              onChanged: _busy
                  ? null
                  : (v) => setState(() => _override = v ?? false),
            ),
          _reasonField(),
          FilledButton.icon(
            onPressed: _busy || _guarantor == null
                ? null
                : () => _run(
                    (s) => s.custody(
                      widget.orderId,
                      guarantorRole: _guarantor!,
                      override: _override,
                      reason: _reason.text,
                    ),
                  ),
            icon: const Icon(Icons.verified_user_outlined),
            label: const Text('إثبات العهدة'),
          ),
          if (can('companies:manage')) ...[
            TextField(
              controller: _delay,
              keyboardType: TextInputType.number,
              inputFormatters: [FinancialInputFormatter()],
              decoration: const InputDecoration(
                labelText: 'تعديل مهلة الإدارة بالساعات',
                hintText: 'من 0 إلى 720',
              ),
            ),
            OutlinedButton(
              onPressed: _busy
                  ? null
                  : () => _run((s) async {
                      final n = int.tryParse(
                        FinancialNumbers.normalize(_delay.text),
                      );
                      if (n == null) {
                        throw StateError('cod_policy_invalid');
                      }
                      await s.setDelayHours(n);
                      return null;
                    }),
              child: const Text('حفظ المهلة'),
            ),
          ],
        ],
        if (can('orders:write') &&
            {'shipped', 'delivered'}.contains(order['status'])) ...[
          const Divider(),
          const BrandSectionTitle('طلب مرتجع مبيعات'),
          for (final line in (bill['items'] as List).whereType<Map>())
            _quantityField(line),
          if (order['payment_method'] != 'cod' ||
              order['status'] != 'delivered' ||
              !can('accounting:write'))
            _reasonField(),
          CheckboxListTile(
            value: _delivery,
            title: const Text('رد رسوم التوصيل مع المرتجع الكامل'),
            onChanged: _busy
                ? null
                : (v) => setState(() => _delivery = v ?? false),
          ),
          FilledButton.icon(
            key: const ValueKey('aftercare-request'),
            onPressed: _busy
                ? null
                : () => _run((s) async {
                    final q = <String, int>{};
                    for (final e in _quantities.entries) {
                      if (e.value.text.isNotEmpty) {
                        final n = int.tryParse(
                          FinancialNumbers.normalize(e.value.text),
                        );
                        if (n == null || n <= 0) {
                          throw StateError('sales_return_input_invalid');
                        }
                        q[e.key] = n;
                      }
                    }
                    final result = await s.requestReturn(
                      widget.orderId,
                      operationId: _requestKey,
                      quantities: q,
                      reason: _reason.text,
                      refundDelivery: _delivery,
                    );
                    _requestKey =
                        'return-${DateTime.now().microsecondsSinceEpoch}';
                    for (final c in _quantities.values) {
                      c.clear();
                    }
                    return result;
                  }),
            icon: const Icon(Icons.assignment_return_outlined),
            label: const Text('إرسال للمستودع دون ترحيل'),
          ),
        ],
        for (final row in rows)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('مرتجع ${row['id']} • ${money(row['amount_minor'])}'),
                  SnapshotDocumentAction(
                    companyId: company,
                    documentId: '${row['id']}',
                    scopeKey: widget.orderId,
                    label: 'معاينة إشعار المرتجع',
                    canRead: (r) =>
                        r.read(selectedCompanyProvider) == company &&
                        (r
                                    .read(sessionProvider)
                                    .asData
                                    ?.value
                                    ?.hasPermissionFor(
                                      company,
                                      'accounting:read',
                                    ) ==
                                true ||
                            r
                                    .read(sessionProvider)
                                    .asData
                                    ?.value
                                    ?.hasPermissionFor(
                                      company,
                                      'accounting:write',
                                    ) ==
                                true),
                    snapshot: (r) => RecordPrintProjection(
                      LocalEntityStore(
                        r.read(localDatabaseProvider).requireValue,
                      ),
                      company,
                    ).salesReturn('${row['id']}'),
                  ),

                  Text(
                    row['status'] == 'posted'
                        ? 'تم الاستلام والترحيل'
                        : 'بانتظار تأكيد المستودع',
                  ),
                  if (row['status'] == 'awaiting_warehouse' &&
                      can('inventory:write'))
                    _inspectionControls(row),
                ],
              ),
            ),
          ),
        _settlement(company),
      ],
    );
  }

  Widget _reasonField() => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: TextField(
      controller: _reason,
      enabled: !_busy,
      maxLength: 500,
      decoration: const InputDecoration(
        labelText: 'السبب الموثق',
        hintText: 'سبب المرتجع أو قرار الإدارة',
      ),
    ),
  );
  Widget _quantityField(Map line) {
    final id = '${line['variantId'] ?? line['variant_id']}';
    final c = _quantities.putIfAbsent(id, TextEditingController.new);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: TextField(
        key: ValueKey('return-qty-$id'),
        controller: c,
        enabled: !_busy,
        keyboardType: TextInputType.number,
        inputFormatters: [FinancialInputFormatter()],
        decoration: InputDecoration(
          labelText: 'كمية مرتجعة • ${line['name_ar'] ?? line['name'] ?? id}',
          hintText: 'اتركه فارغًا عند عدم الإرجاع',
        ),
      ),
    );
  }
}
