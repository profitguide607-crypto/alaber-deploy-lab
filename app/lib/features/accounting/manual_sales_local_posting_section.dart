import 'package:flutter/material.dart';

import '../../core/widgets/status_snack.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_entity_store.dart';
import '../../core/session/session_providers.dart';
import 'manual_sales_posting.dart';

/// ترحيل فاتورة مبيعات يدوية محلياً — المسار الأساسي. لا يعتمد على الشبكة:
/// القيد والمخزون ودفتر العميل يُثبتون فوراً في القاعدة المحلية.
Future<String> postManualSalesLocally({
  required WidgetRef ref,
  required LocalEntityStore store,
  required String actor,
  required String companyId,
  required String customerId,
  String? customerName,
  required String warehouseId,
  required String currency,
  required List<SalesLineInput> lines,
  bool cash = false,
}) {
  final engine = SalesPostingEngine(store);
  final invoiceId =
      'MS-${DateTime.now().toUtc().microsecondsSinceEpoch}';
  final posted = engine.postInvoice(
    invoiceId: invoiceId,
    actor: actor,
    companyId: companyId,
    customerId: customerId,
    customerName: customerName,
    warehouseId: warehouseId,
    currency: currency,
    lines: lines,
    rateMicro: 1000000,
    cash: cash,
  );
  return Future.value(
    'رُحّلت $invoiceId: مدين = دائن = '
    '${posted.entry.totalDebit} ${posted.currency}',
  );
}

/// مردود مبيعات مرتبط بفاتورة مرحّلة: البحث برقمها، سحب بنودها بالمتبقي،
/// وترحيل قيد عكسي متوازن — بنفس فلسفة مردود المشتريات.
class ManualSalesReturnSection extends ConsumerStatefulWidget {
  const ManualSalesReturnSection({
    required this.companyId,
    required this.store,
    super.key,
  });

  final String companyId;
  final LocalEntityStore store;

  @override
  ConsumerState<ManualSalesReturnSection> createState() =>
      _ManualSalesReturnSectionState();
}

class _ManualSalesReturnSectionState
    extends ConsumerState<ManualSalesReturnSection> {
  final _search = TextEditingController();
  final _quantities = <String, TextEditingController>{};
  SalesInvoiceView? _invoice;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _search.dispose();
    for (final controller in _quantities.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _find() {
    final engine = SalesPostingEngine(widget.store);
    try {
      setState(() {
        _error = null;
        _invoice = engine.invoiceView(widget.companyId, _search.text);
        _quantities
          ..forEach((_, c) => c.dispose())
          ..clear();
        if (_invoice != null) {
          for (final line in _invoice!.lines) {
            _quantities[line.productId] = TextEditingController(
              text: '${line.remaining}',
            );
          }
        }
      });
    } on StateError catch (error) {
      setState(() => _error = _text(error.message));
    }
  }

  String _text(String code) => switch (code) {
    'sales_invoice_not_found' => 'لا توجد فاتورة مرحّلة بهذا الرقم.',
    'sales_return_exceeds_invoiced' => 'الكمية تفوق المتبقي للإرجاع.',
    'sales_return_quantity_invalid' => 'كمية المردود غير صالحة.',
    'sales_history_requires_review' => 'سجل الفاتورة يحتاج مراجعة.',
    _ => 'تعذر إتمام العملية: $code',
  };

  void _post() {
    final invoice = _invoice;
    if (invoice == null || _busy) return;
    final actor = ref.read(sessionProvider).asData?.value?.id;
    if (actor == null || actor.isEmpty) {
      setState(() => _error = 'يلزم مستخدم نشط لترحيل المردود.');
      return;
    }
    final lines = <SalesLineInput>[];
    for (final line in invoice.lines) {
      final quantity = int.tryParse(_quantities[line.productId]!.text.trim());
      if (quantity == null || quantity == 0) continue;
      if (quantity < 0 || quantity > line.remaining) {
        setState(() => _error = 'الكمية تفوق المتبقي للإرجاع.');
        return;
      }
      lines.add(
        SalesLineInput(
          productId: line.productId,
          quantity: quantity,
          unitCost: line.unitCost,
          taxBp: line.taxBp,
        ),
      );
    }
    if (lines.isEmpty) {
      setState(() => _error = 'أدخل كمية واحدة على الأقل للإرجاع.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final engine = SalesPostingEngine(widget.store);
      final returnId = 'MSR-${DateTime.now().toUtc().microsecondsSinceEpoch}';
      final posted = engine.postReturn(
        returnId: returnId,
        actor: actor,
        companyId: widget.companyId,
        invoiceId: invoice.invoiceId,
        lines: lines,
      );
      final balance = engine.customerBalance(
        widget.companyId,
        invoice.customerId,
      );
      if (mounted) {
        showStatusSnack(
          context,
          'رُحّل المردود $returnId: مدين = دائن = '
              '${posted.entry.totalDebit} ${posted.currency} · '
              'رصيد العميل: $balance',
          status: SnackStatus.success,
        );
        _search.clear();
        setState(() => _invoice = null);
      }
    } on StateError catch (error) {
      if (mounted) setState(() => _error = _text(error.message));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final invoice = _invoice;
    return Card(
      key: const ValueKey('manual-sales-return-card'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'مردود مبيعات من فاتورة مرحّلة',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _find(),
              decoration: InputDecoration(
                labelText: 'ابحث برقم فاتورة المبيعات',
                suffixIcon: IconButton(
                  tooltip: 'بحث',
                  onPressed: _find,
                  icon: const Icon(Icons.search),
                ),
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _error!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ),
            if (invoice != null) ...[
              const SizedBox(height: 8),
              Text(
                'فاتورة ${invoice.invoiceId} · عميل: '
                '${invoice.customerName ?? invoice.customerId}',
              ),
              for (final line in invoice.lines)
                Row(
                  children: [
                    Expanded(child: Text(line.productId)),
                    Text('المتبقي: ${line.remaining}'),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 90,
                      child: TextField(
                        controller: _quantities[line.productId],
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'الكمية',
                        ),
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: _busy ? null : _post,
                icon: const Icon(Icons.undo),
                label: Text(_busy ? 'جارٍ الترحيل…' : 'ترحيل المردود'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
