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

class ManualSalesScreen extends ConsumerStatefulWidget {
  const ManualSalesScreen({super.key});
  @override
  ConsumerState<ManualSalesScreen> createState() => _ManualSalesScreenState();
}

class _ManualSalesScreenState extends ConsumerState<ManualSalesScreen> {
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
  Widget build(BuildContext context) {
    final user = ref.watch(sessionProvider).asData?.value;
    final companies =
        ref.watch(statementCompaniesProvider).asData?.value ??
        const <StatementCompany>[];
    final allowed = companies
        .where(
          (company) =>
              user?.hasPermissionFor(company.id, 'accounting:write') == true,
        )
        .toList(growable: false);
    if (allowed.isEmpty) return const SizedBox.shrink();
    _companyId ??= allowed.first.id;
    if (!allowed.any((company) => company.id == _companyId)) {
      final previous = _companyId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _companyId != previous) return;
        setState(() {
          _companyId = null;
          _clearCompanyDraft();
        });
      });
      return const SizedBox.shrink();
    }
    final company = allowed.firstWhere((item) => item.id == _companyId);
    final canUseCash =
        user?.hasPermissionFor(company.id, 'payments:write') == true;
    final optionsAsync = ref.watch(manualSalesOptionsProvider(company.id));
    final options = optionsAsync.asData?.value ?? const <String, dynamic>{};
    final warehouses = (options['warehouses'] as List? ?? const [])
        .whereType<Map>()
        .map((row) => row.cast<String, dynamic>())
        .toList(growable: false);
    final customers =
        ref
            .watch(
              statementCustomersProvider((companyId: company.id, query: '')),
            )
            .asData
            ?.value ??
        const <StatementCustomer>[];
    final customerNames = {
      for (final customer in customers) customer.id: customer.name,
    };
    final tender = resolveManualSalesTender(
      customers: customers,
      customerId: _customerId,
      canUseCash: canUseCash,
      preferredMethod: _paymentMethod,
    );
    final canUseCredit = tender.canUseCredit;
    final paymentMethod = tender.paymentMethod;
    final variants = (options['variants'] as List? ?? const [])
        .whereType<Map>()
        .map((row) => row.cast<String, dynamic>())
        .toList(growable: false);
    final pendingAsync = ref.watch(manualSalesPendingProvider(company.id));
    final pending =
        pendingAsync.asData?.value ?? const <Map<String, dynamic>>[];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final localDb = ref.watch(localDatabaseProvider).asData?.value;
    // إعادة المحاولة تلقائياً عند فشل تحميل الخيارات حتى لا تتجمد الشاشة.
    if (optionsAsync.hasError && !_optionsRetried) {
      _optionsRetried = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.invalidate(manualSalesOptionsProvider(company.id));
      });
    } else if (!optionsAsync.hasError) {
      _optionsRetried = false;
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('فاتورة مبيعات يدوية'),
        actions: [
          const HeaderTools(),
          IconButton(
            key: const Key('open-sales-return'),
            tooltip: 'مردود فاتورة — إرجاع أي فاتورة قديمة',
            icon: const Icon(Icons.assignment_return),
            onPressed: _openReturnDialog,
          ),
          IconButton(
            tooltip: 'مزامنة وتحديث الفواتير',
            onPressed: _syncing ? null : () => _refresh(company.id),
            icon: _syncing
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ManualSalesInvoiceBrowser(
            key: ValueKey(company.id),
            draftNumber: _draftInvoiceNumber ??= newManualSalesNumber(
              localDb == null || localDb.isClosed
                  ? const []
                  : LocalEntityStore(localDb)
                        .list(SalesPostingEngine.invoiceType)
                        .where(
                          (row) =>
                              row['company_id'] == company.id &&
                              row['status'] == 'posted',
                        )
                        .toList(),
            ),
            posted: localDb == null || localDb.isClosed
                ? const []
                : LocalEntityStore(localDb)
                      .list(SalesPostingEngine.invoiceType)
                      .where(
                        (row) =>
                            row['company_id'] == company.id &&
                            row['status'] == 'posted',
                      )
                      .toList(),
            companyId: company.id,
            customers: customers,
          ),
          const Text('فواتير مبيعات لعملاء الجملة'),

          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            key: ValueKey(company.id),
            initialValue: company.id,
            decoration: const InputDecoration(labelText: 'الشركة'),
            items: allowed
                .map(
                  (item) => DropdownMenuItem(
                    value: item.id,
                    child: Text(item.nameAr),
                  ),
                )
                .toList(),
            onChanged: (value) => setState(() {
              _companyId = value;
              _draftInvoiceNumber = null;
              _clearCompanyDraft();
            }),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            key: const Key('invoice-date-picker'),
            onPressed: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _invoiceDate,
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
              );
              if (picked != null) setState(() => _invoiceDate = picked);
            },
            icon: const Icon(Icons.event),
            label: Text(
              'تاريخ الفاتورة: '
              '${_invoiceDate.toIso8601String().substring(0, 10)}',
            ),
          ),
          const SizedBox(height: 12),
          if (optionsAsync.isLoading) const LinearProgressIndicator(),
          if (optionsAsync.hasError) const Text('تعذر تحميل المخازن والأصناف.'),
          if (warehouses.isEmpty)
            const Text('لا يوجد مخزن متاح ضمن نطاقك لهذه الشركة.'),
          if (variants.isEmpty)
            Column(
              children: [
                const Text('لا توجد أصناف فعالة متاحة لإصدار الفواتير.'),
                const SizedBox(height: 8),
                // R165 (إصلاح 8): حالة فارغة إرشادية — زر ينقل إلى شاشة
                // الكتالوج لإضافة المنتجات (بنفس هوية أزرار النظام).
                FilledButton.tonalIcon(
                  onPressed: () => context.push('/admin/catalog'),
                  icon: const Icon(Icons.add_shopping_cart_outlined),
                  label: const Text('إضافة منتجات من الكتالوج'),
                ),
              ],
            ),
          DropdownButtonFormField<String>(
            initialValue: warehouses.any((row) => row['id'] == _warehouseId)
                ? _warehouseId
                : null,
            decoration: const InputDecoration(
              labelText: 'المخزن الذي سيصرف منه المخزون',
            ),
            items: warehouses
                .map(
                  (warehouse) => DropdownMenuItem(
                    value: warehouse['id']?.toString(),
                    child: Text(
                      '${warehouse['code']} — ${warehouse['name_ar'] ?? warehouse['name_en']}',
                    ),
                  ),
                )
                .toList(),
            onChanged: (value) => setState(() => _warehouseId = value),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            decoration: const InputDecoration(labelText: 'العميل'),
            key: ValueKey((company.id, _customerId)),
            initialValue: customers.any((c) => c.id == _customerId)
                ? _customerId
                : null,
            isExpanded: true,
            items: [
              for (final c in customers)
                DropdownMenuItem(
                  value: c.id,
                  child: Text('${c.name} (${c.type})'),
                ),
            ],
            onChanged: (value) => setState(() {
              _customerId = value;
              final selected = customers.where((item) => item.id == value);
              final creditApproved =
                  selected.isNotEmpty &&
                  selected.first.type == 'credit' &&
                  selected.first.creditStatus == 'approved';
              _paymentMethod = creditApproved
                  ? 'credit'
                  : canUseCash
                  ? 'cash'
                  : 'credit';
            }),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            key: ValueKey((company.id, _currency)),
            initialValue: _currency,
            decoration: const InputDecoration(labelText: 'العملة'),
            items: [
              for (final unit in currencies)
                DropdownMenuItem(value: unit.code, child: Text(unit.code)),
            ],
            onChanged: (value) => setState(() => _currency = value),
          ),
          const SizedBox(height: 16),
          for (var index = 0; index < _lines.length; index++)
            _lineEditor(company.id, index, variants),
          // R173: بطاقة الإجماليات قبل الترحيل — نفس فلسفة فاتورة المشتريات
          // (إجمالي قبل الضريبة/الخصم/الضريبة/إجمالي الفاتورة) محسوبة محلياً.
          if (_salesTotalsPreview() != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: _salesTotalsPreview()!.entries
                      .map(
                        (entry) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: Text(switch (entry.key) {
                                  'gross' => 'الإجمالي قبل الخصم',
                                  'discount' => 'الخصم',
                                  'tax' => 'الضريبة',
                                  _ => 'إجمالي الفاتورة',
                                }),
                              ),
                              Text(
                                '${entry.value} ${_currency ?? ''}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
            ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: _saving
                  ? null
                  : () => setState(() => _lines.add(_ManualSalesLineDraft())),
              icon: const Icon(Icons.add),
              label: const Text('إضافة صنف'),
            ),
          ),
          const SizedBox(height: 8),
          ManualSalesPaymentSelector(
            selection: tender,
            canUseCash: canUseCash,
            onChanged: (method) => setState(() => _paymentMethod = method),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _saving || paymentMethod == null
                ? null
                : () => _postLocally(
                    paymentMethod: paymentMethod,
                    canUseCash: canUseCash,
                    canUseCredit: canUseCredit,
                    customerNames: customerNames,
                    warehouseIds: warehouses.map((row) => row['id']).toSet(),
                    variantIds: variants
                        .map((row) => row['variant_id'])
                        .toSet(),
                  ),
            icon: const Icon(Icons.post_add),
            label: Text(_saving ? 'جارٍ الحفظ…' : 'حفظ وترحيل'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _saving || paymentMethod == null
                ? null
                : () => _save(
                    paymentMethod: paymentMethod,
                    canUseCash: canUseCash,
                    canUseCredit: canUseCredit,
                    customerNames: customerNames,
                    warehouseIds: warehouses.map((row) => row['id']).toSet(),
                    variantIds: variants
                        .map((row) => row['variant_id'])
                        .toSet(),
                  ),
            icon: const Icon(Icons.send),
            label: const Text('إرسال لعميل المتجر'),
          ),
          const SizedBox(height: 28),
          const Text(
            'فواتير بانتظار الإكمال',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          if (pendingAsync.isLoading)
            const LinearProgressIndicator()
          else if (pendingAsync.hasError)
            const Text('تعذر قراءة القائمة.')
          else if (pending.isEmpty)
            const Text('لا توجد فواتير بانتظار الإكمال.')
          else
            for (final row in pending)
              manualSalesPendingCard(
                row,
                _syncing ? null : (key) => _retry(company.id, key),
              ),
          if (localDb != null && !localDb.isClosed)
            ManualSalesReturnSection(
              companyId: company.id,
              store: LocalEntityStore(localDb),
            ),
          // تقارير فواتير المبيعات أسفل الشاشة — فلسفة تقارير القيد اليدوي
          // وسندات القبض/الصرف، مع فلاتر الصنف/التاريخ/العميل/العملة.
          const SizedBox(height: 24),
          const Text(
            'تقارير فواتير المبيعات',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          ManualSalesInvoiceReportSection(
            companyId: company.id,
            customers: customers,
            variants: variants,
          ),
        ],
      ),
    );
  }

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
