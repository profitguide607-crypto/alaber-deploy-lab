import '../../core/widgets/header_tools.dart';
import '../../core/widgets/status_snack.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/session/session_providers.dart';
import '../../core/sync/sync_providers.dart';
import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../catalog/catalog_repository.dart';
import 'manual_sales_local_posting_section.dart';
import '../orders/customer_statement_repository.dart';
import 'manual_sales_posting.dart';
import 'manual_sales_repository.dart';
import 'manual_sales_invoice_report_section.dart';
import 'manual_sales_payment_selector.dart';
import 'manual_sales_pending_card.dart';
import 'manual_sales_invoice_browser.dart';

part 'manual_sales_line_draft.dart';
part 'manual_sales_screen_actions.dart';
part 'manual_sales_screen_sections.dart';

class ManualSalesScreen extends ConsumerStatefulWidget {
  const ManualSalesScreen({super.key});
  @override
  ConsumerState<ManualSalesScreen> createState() => _ManualSalesScreenState();
}

class _ManualSalesScreenState extends ConsumerState<ManualSalesScreen> {
  void safeSetState(void Function() fn) => setState(fn);
  String? _companyId;
  String? _warehouseId;
  String? _customerId;
  String? _currency;
  String _paymentMethod = 'credit';
  final List<_ManualSalesLineDraft> _lines = [_ManualSalesLineDraft()];
  String? _draftInvoiceNumber;
  DateTime _invoiceDate = DateTime.now();
  bool _saving = false;
  bool _syncing = false;
  bool _optionsRetried = false;
  void _clearCompanyDraft() {
    _warehouseId = null;
    _customerId = null;
    _currency = null;
    _paymentMethod = 'credit';
    _invoiceDate = DateTime.now();
    for (final line in _lines) {
      line.variantId = null;
      line.quantity.text = '1';
      line.unitPrice.text = '0';
    }
  }

  @override
  void dispose() {
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _buildScreen(context);

  Future<void> _save({
    required String paymentMethod,
    required bool canUseCash,
    required bool canUseCredit,
    required Map<String, String> customerNames,
    required Set<Object?> warehouseIds,
    required Set<Object?> variantIds,
  }) async {
    if (_saving) return;
    final companyId = _companyId;
    final warehouseId = _warehouseId;
    final customerId = _customerId;
    if (companyId == null ||
        warehouseId == null ||
        customerId == null ||
        !warehouseIds.contains(warehouseId) ||
        !customerNames.containsKey(customerId)) {
      _message('اختر الشركة والمخزن والعميل أولاً.');
      return;
    }
    if (paymentMethod == 'cash' && !canUseCash) {
      _message('النقدي يتطلب صلاحية تسجيل المقبوضات لهذه الشركة.');
      return;
    }
    final lines = <Map<String, dynamic>>[];
    final variants = <String>{};
    for (final draft in _lines) {
      final variantId = draft.variantId;
      final quantity = int.tryParse(draft.quantity.text.trim());
      final unitPriceMinor = int.tryParse(draft.unitPrice.text.trim());
      if (variantId == null ||
          !variantIds.contains(variantId) ||
          quantity == null ||
          quantity < 1 ||
          unitPriceMinor == null ||
          unitPriceMinor < 0) {
        _message('أكمل الصنف والكمية والسعر لكل بند.');
        return;
      }
      if (!variants.add(variantId)) {
        _message('اجمع كمية الصنف نفسه في بند واحد بدلاً من تكراره.');
        return;
      }
      lines.add({
        'variantId': variantId,
        'quantity': quantity,
        'unitPriceMinor': unitPriceMinor,
      });
    }
    if (lines.every((line) => line['unitPriceMinor'] == 0)) {
      _message('الفاتورة المجانية غير مدعومة؛ يلزم مسار محاسبي مستقل لها.');
      return;
    }

    setState(() => _saving = true);
    try {
      await ref
          .read(manualSalesRepositoryProvider)
          .create(
            companyId: companyId,
            warehouseId: warehouseId,
            customerId: customerId,
            customerName: customerNames[customerId],
            paymentMethod: paymentMethod,
            lines: lines,
            idempotencyKey:
                'manual-${DateTime.now().toUtc().microsecondsSinceEpoch}',
          );
      if (!mounted) return;
      setState(_clearCompanyDraft);
      ref.invalidate(manualSalesReportProvider);
      ref.invalidate(manualSalesPendingProvider(companyId));
      _message('تم إصدار الفاتورة.');
    } catch (error) {
      if (mounted) {
        ref.invalidate(manualSalesPendingProvider(companyId));
        _message(
          'تعذر إرسال الفاتورة؛ راجع الصلاحية أو بيانات الطلب ثم أعد المحاولة.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
