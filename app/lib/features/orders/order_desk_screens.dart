import '../../modules/assistant/presentation/order_assistant_guidance.dart';
import '../customers/customer_membership_offer.dart';
import '../customers/collection_membership_prompt.dart';
import '../../core/widgets/header_tools.dart';
import 'sales_aftercare_panel.dart';
import 'customer_receipt_screen.dart';
import '../shipping/carrier_assignment_action.dart';
import '../accounting/local_sales_accounting.dart';
import '../catalog/catalog_repository.dart';
import '../../core/theme/brand_components.dart';
import '../catalog/catalog_image_view.dart';
import 'local_order_workflow.dart';
import 'order_routing.dart';
import '../../core/formatting/financial_numbers.dart';
import '../accounting/payment_destination_store.dart';
import '../catalog/engine/catalog_engine_models.dart';
import '../cart/commerce_repository.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import 'package:app/core/widgets/status_snack.dart';

part 'order_desk_collection.dart';
part 'order_desk_routing.dart';
part 'order_desk_tax.dart';

/// ثلاثة أوضاع لشاشة واحدة: إدارة الطلبات، الموافقات، والسداد.
/// تقرأ من السجل المحلي فقط (local-first) وتكتب الحالة فيه مباشرة،
/// فلا تحتاج اتصالاً. كل إجراء يُقيَّد بصلاحية مستقلة.
enum OrderDeskMode { management, approvals, settlement }

class OrderDeskScreen extends ConsumerStatefulWidget {
  const OrderDeskScreen({super.key, required this.mode});
  final OrderDeskMode mode;

  @override
  ConsumerState<OrderDeskScreen> createState() => _OrderDeskScreenState();
}

class _OrderDeskScreenState extends ConsumerState<OrderDeskScreen> {
  void _refreshState(VoidCallback change) => setState(change);
  String? _statusFilter;
  String? _collectorFilter;
  String? _driverFilter;
  String? _cashFilter;
  bool _busy = false;

  String get _permission => switch (widget.mode) {
    OrderDeskMode.management => 'screen:order-management',
    OrderDeskMode.approvals => 'screen:approvals',
    OrderDeskMode.settlement => 'screen:customer-credit',
  };

  String get _title => switch (widget.mode) {
    OrderDeskMode.management => 'إدارة الطلبات',
    OrderDeskMode.approvals => 'الموافقات على المبيعات',
    OrderDeskMode.settlement => 'السداد والتحصيل',
  };

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(localDatabaseProvider);
    final session = ref.watch(sessionProvider).asData?.value;
    final companyId = ref.watch(selectedCompanyProvider);
    final allowed =
        session != null &&
        (session.isWorkspaceOwner ||
            (companyId != null &&
                session.hasPermissionFor(companyId, _permission)));

    return Scaffold(
      appBar: AppBar(
        title: Text(_title),
        actions: [
          const HeaderTools(),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'تحديث',
            onPressed: () => setState(() {}),
          ),
        ],
      ),
      body: !allowed
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('ليس لديك صلاحية هذا القسم. راجع شاشة الصلاحيات.'),
              ),
            )
          : db.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('تعذر فتح السجل المحلي: $e')),
              data: (database) => _body(database, companyId),
            ),
    );
  }

  Widget _body(LocalDatabase database, String? companyId) {
    final store = LocalEntityStore(database);
    final rows = <Map<String, dynamic>>[];
    for (final type in const ['order', 'sales_order', 'commerce_order']) {
      for (final row in store.list(type)) {
        final c = (row['company_id'] ?? row['_company'])?.toString();
        if (companyId == null || c != companyId) continue;
        final invoice = LocalSalesAccounting(store).invoice(c!, '${row['id']}');
        rows.add({
          ...row,
          if (invoice != null) ...{
            'paid_minor': invoice['paid_minor'],
            'balance_minor': invoice['balance_minor'],
            'payment_status': invoice['payment_status'],
            'invoice_number': invoice['invoice_number'],
            'invoice_status': invoice['status'],
          },
          '_type': type,
        });
      }
    }
    rows.sort(
      (a, b) => (b['created_at'] ?? '').toString().compareTo(
        (a['created_at'] ?? '').toString(),
      ),
    );
    final statuses = <String>{
      'الكل',
      if (widget.mode == OrderDeskMode.approvals) 'pending_approval',
    };
    for (final r in rows) {
      final s = (r['status'] ?? '').toString();
      if (s.isNotEmpty) statuses.add(s);
    }
    final activeFilter =
        _statusFilter ??
        (widget.mode == OrderDeskMode.approvals ? 'pending_approval' : 'الكل');
    final filtered = _applyRoutingFilters(
      activeFilter == 'الكل'
          ? rows
          : rows
                .where((r) => (r['status'] ?? '').toString() == activeFilter)
                .toList(),
    );

    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              for (final s in statuses)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: ChoiceChip(
                    label: Text(
                      s == 'الكل' ? s : _statusLabel(s),
                      style: const TextStyle(fontSize: 14),
                    ),
                    selected: activeFilter == s,
                    onSelected: (_) => setState(() => _statusFilter = s),
                  ),
                ),
            ],
          ),
        ),
        _routingFilterBar(rows),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      widget.mode == OrderDeskMode.approvals
                          ? 'لا توجد طلبات بانتظار الموافقة.'
                          : 'لا توجد طلبات بعد.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, i) => _card(database, filtered[i]),
                ),
        ),
      ],
    );
  }

  Widget _card(LocalDatabase database, Map<String, dynamic> row) {
    final id = (row['id'] ?? '').toString();
    final number = (row['order_number'] ?? row['number'] ?? id).toString();
    final status = (row['status'] ?? 'غير محدد').toString();
    final customer = row['customer_name'] ?? row['customer_id'] ?? '';
    final actions = switch (widget.mode) {
      OrderDeskMode.management => <String, String>{
        if (status == 'pending_approval') 'اعتماد الطلب': 'approved',
        if (status == 'approved') 'بدء التجهيز': 'preparing',
        if (status == 'preparing') 'شحن الطلب': 'shipped',
        if (status == 'shipped') 'تأكيد التسليم': 'delivered',
        if (LocalOrderWorkflow.nextStates[status]?.contains('cancelled') ==
            true)
          'إلغاء': 'cancelled',
      },
      OrderDeskMode.approvals => <String, String>{
        if (status == 'pending_approval') 'موافقة': 'approved',
        if (status == 'pending_approval') 'رفض': 'rejected',
      },
      OrderDeskMode.settlement => <String, String>{
        if ({
              'approved',
              'preparing',
              'shipped',
              'delivered',
            }.contains(status) &&
            row['invoice_status'] != 'void' &&
            row['balance_minor'] is int &&
            (row['balance_minor'] as int) > 0)
          'تسجيل تحصيل': 'collect',
      },
    };
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'طلب رقم $number',
                    style: Theme.of(context).textTheme.titleSmall,

                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: _statusColor(status),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    _statusLabel(status),
                    style: const TextStyle(fontSize: 13, color: Colors.white),
                  ),
                ),
              ],
            ),
            OrderAssistantGuidance(order: row),
            CustomerMembershipOffer(order: row),
            if (status == 'shipped' &&
                row['payment_status'] != 'paid' &&
                row['balance_minor'] is int &&
                (row['balance_minor'] as int) > 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'تنبيه: قبل تأكيد التسليم، استكمل تحصيل الرصيد المتبقي من شاشة التحصيل عند الحاجة.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            const SizedBox(height: 12),
            Text(
              'العميل: $customer',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'إجمالي الطلب',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  Text(
                    _amount(row),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  Text(
                    'الدفع: ${_paymentLabel(row['payment_method'])}',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
            if (row['payment_method_label'] != null)
              Text('طريقة الدفع: ${row['payment_method_label']}'),
            if (row['payment_reference'] != null)
              Text('رقم العملية: ${row['payment_reference']}'),
            if (row['payment_status'] == 'awaiting_review')
              const Text('إثبات الدفع بانتظار المراجعة الإدارية'),
            const SizedBox(height: 10),
            for (final indexed in (row['items'] as List? ?? []).indexed)
              _line(
                row,
                indexed.$1,
                Map<String, dynamic>.from(indexed.$2 as Map),
              ),
            Text(
              'رسوم التوصيل: ${CatalogMoney2((row['delivery_fee_minor'] as num?)?.toInt() ?? 0, row['currency']?.toString() ?? 'YER').format()}',
            ),
            _taxAndDiscount(database, row),
            if (row['paid_minor'] != null)
              Text(
                'المدفوع: ${row['paid_minor']} · المتبقي: ${row['balance_minor']}',
              ),
            _routingSummary(row),
            _stampFooter(row),
            _routingActions(database, row),
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final entry in actions.entries)
                    BrandActionButton(
                      label: entry.key,
                      action: switch (entry.value) {
                        'approved' ||
                        'delivered' ||
                        'collect' => BrandAction.approve,
                        'rejected' || 'cancelled' => BrandAction.reject,
                        'preparing' => BrandAction.pending,
                        _ => BrandAction.neutral,
                      },
                      onPressed: _busy
                          ? null
                          : () => _setStatus(
                              database,
                              row,
                              entry.value,
                              entry.key,
                            ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _setStatus(
    LocalDatabase database,
    Map<String, dynamic> row,
    String status,
    String label,
  ) async {
    setState(() => _busy = true);
    final type = (row['_type'] ?? 'order').toString();
    final id = (row['id'] ?? '').toString();
    try {
      if (type != 'order') throw StateError('unsupported_order_type');
      if (status == 'delivered' &&
          row['recognition_policy'] == 'on_receipt_v1') {
        await Navigator.of(context).push<void>(
          MaterialPageRoute(builder: (_) => CustomerReceiptScreen(orderId: id)),
        );
        ref.invalidate(ordersProvider);
        ref.invalidate(orderDetailProvider(id));
        return; // Same local consent/payment gates, not an HTTP status update.
      }
      if (status == 'collect') {
        if (!await _collect(row)) return;
      } else {
        await ref.read(localOrderWorkflowProvider).transition(id, status);
      }
      ref.invalidate(ordersProvider);
      ref.invalidate(productsProvider);
      ref.invalidate(orderDetailProvider(id));
      if (mounted) {
        showAutoSnack(context, 'تم $label');
      }
    } catch (error) {
      if (mounted) {
        showAutoSnack(context, _actionError(error));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String _actionError(Object error) {
    final code = error is StateError ? error.message : '';
    return switch (code) {
      'stock_ledger_reconciliation_required' ||
      'stock_value_reconciliation_required' ||
      'stock_journal_evidence_invalid' ||
      'stock_value_evidence_invalid' ||
      'stock_quantity_evidence_invalid' ||
      'stock_movement_kind_requires_review' => 'توقف الشحن: يلزم مطابقة قيمة المخزون مع دفتر اليومية. لم تُعدّل الأرصدة التاريخية.',
      'stock_opening_receipt_required' => 'توقف الشحن: كمية بطاقة الصنف لا تكفي لإثبات التكلفة. يلزم مستند افتتاح أو استلام معتمد.',
      'stock_currency_conversion_required' => 'توقف الشحن: عملة تكلفة المخزون مختلفة. يلزم مسار تحويل معتمد؛ لا تُجمع العملات.',
      'insufficient_valued_stock' || 'insufficient_stock' =>
        'توقف الشحن: الكمية ذات التكلفة المثبتة غير كافية.',
      'stock_inventory_account_requires_configuration' ||
      'stock_posting_account_invalid' => 'توقف الشحن: راجع حسابات المخزون والتكلفة والتوصيل وصلاحيتها للعملة المحددة.',
      'stock_idempotency_conflict' ||
      'shipment_history_requires_review' ||
      'stock_journal_evidence_required' => 'توقف الشحن: توجد حركة سابقة غير مطابقة. يلزم مراجعتها دون إنشاء حركة مكررة.',
      _ => 'تعذر تنفيذ الإجراء. تحقق من الصلاحيات والحسابات ورصيد الطلب.',
    };
  }

  static String _statusLabel(String status) => switch (status) {
    'pending_approval' => 'بانتظار الموافقة',
    'approved' => 'معتمد',
    'preparing' => 'قيد التجهيز',
    'shipped' => 'تم الشحن',
    'delivered' => 'تم التسليم',
    'settled' => 'محصّل',
    'partially_paid' => 'سداد جزئي',
    'rejected' => 'مرفوض',
    'cancelled' => 'ملغى',
    _ => status,
  };

  static Color _statusColor(String status) => switch (status) {
    'pending_approval' => const Color(0xFF854D0E),
    'approved' => const Color(0xFF166534),
    'preparing' => const Color(0xFF92400E),
    'shipped' => const Color(0xFF2563EB),
    'delivered' => const Color(0xFF0F766E),
    'settled' => const Color(0xFF15803D),
    'partially_paid' => const Color(0xFFB45309),
    'rejected' => const Color(0xFF991B1B),
    'cancelled' => const Color(0xFF525252),
    _ => const Color(0xFF6B7280),
  };

  static String _paymentLabel(Object? method) => switch (method?.toString()) {
    'cod' => 'عند الاستلام',
    'bank' => 'تحويل بنكي',
    'wallet' => 'محفظة',
    _ => '—',
  };

  static String _amount(Map<String, dynamic> row) {
    final value = row['total_minor'] ?? row['total'] ?? row['grand_total'];
    final number = value is num ? value.toInt() : int.tryParse('$value') ?? 0;
    return CatalogMoney2(number, row['currency']?.toString() ?? 'YER').format();
  }
}
