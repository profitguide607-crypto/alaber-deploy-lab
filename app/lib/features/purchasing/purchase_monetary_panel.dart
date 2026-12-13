import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/formatting/financial_numbers.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import 'local_purchase_posting_repository.dart';
import 'purchase_posting.dart';
import 'purchasing_repository.dart';
import 'supplier_fx_correction_controls.dart';
import '../account/currency_settings_models.dart';

/// Extends the existing invoice detail; no second settlement screen or store.
class PurchaseMonetaryPanel extends ConsumerStatefulWidget {
  const PurchaseMonetaryPanel({
    super.key,
    required this.company,
    required this.invoiceId,
  });
  final String company, invoiceId;
  @override
  ConsumerState<PurchaseMonetaryPanel> createState() =>
      _PurchaseMonetaryPanelState();
}

class _PurchaseMonetaryPanelState extends ConsumerState<PurchaseMonetaryPanel> {
  final _amount = TextEditingController(),
      _rate = TextEditingController(),
      _reason = TextEditingController();
  String _kind = 'settlement';
  String? _payment, _operationId, _message;
  Map<String, dynamic>? _review;
  bool _busy = false;

  @override
  void dispose() {
    _amount.dispose();
    _rate.dispose();
    _reason.dispose();
    super.dispose();
  }

  void _change(VoidCallback action) => setState(() {
    action();
    _review = null;
    _operationId = null;
    _message = null;
  });

  int _digits(LocalEntityStore store, String code) {
    final rows = store
        .list('currency')
        .where((r) => (r['code'] ?? r['id']) == code)
        .toList();
    if (rows.length != 1 || rows.single['minor_unit'] is! int) {
      throw StateError('currency_precision_required');
    }
    return rows.single['minor_unit'] as int;
  }

  void _preview(LocalEntityStore store, Map<String, dynamic> position) {
    try {
      if (_reason.text.trim().length < 10) {
        throw StateError('monetary_reason_required');
      }
      final foreign = _kind == 'revaluation'
          ? position['foreign_minor'] as int
          : FinancialNumbers.parseMinor(
              _amount.text,
              _digits(store, '${position['currency']}'),
            );
      final plan = PurchasePostingEngine(store).previewMonetary(
        company: widget.company,
        invoiceId: widget.invoiceId,
        kind: _kind,
        foreignMinor: foreign,
        rateMicro: CurrencyRateValue.fromDecimal(
          FinancialNumbers.normalize(_rate.text),
        ).micro,
        at: DateTime.now().toUtc(),
        paymentAccount: _kind.startsWith('settlement') ? _payment ?? '' : '',
      );
      setState(() {
        _review = plan;
        _operationId = 'supplier-${DateTime.now().microsecondsSinceEpoch}';
        _message = null;
      });
    } catch (error) {
      setState(() {
        _review = null;
        _message = _error(error);
      });
    }
  }

  Future<void> _post(LocalEntityStore store, String actor) async {
    if (_busy || _review == null || _operationId == null) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(localPurchasePostingRepositoryProvider)
          .postMonetary(
            company: widget.company,
            store: store,
            actor: actor,
            invoiceId: widget.invoiceId,
            operationId: _operationId!,
            reason: _reason.text,
            reviewed: _review!,
          );
      if (!mounted) return;
      ref.invalidate(
        purchaseOrderDetailProvider('${widget.company}:${widget.invoiceId}'),
      );
      ref.invalidate(purchaseOrdersProvider(widget.company));
      setState(() {
        _review = null;
        _operationId = null;
        _message = 'حُفظت العملية وقيدها؛ لا يُعد ذلك قبول اختبار مالي.';
      });
    } catch (error) {
      if (mounted) setState(() => _message = _error(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _error(Object error) {
    final code = error is StateError ? error.message : 'invalid_input';
    return switch (code) {
      'approved_exchange_rate_required' || 'purchase_rate_not_approved' => 'أدخل سعر الصرف المعتمد في إعدادات العملات، ولا يُقبل سعر يدوي غير مطابق.',
      'functional_cash_insufficient_or_unproven' => 'رصيد حساب الدفع غير كافٍ أو لا يوجد دليل دفتري صالح عليه؛ لا يُنشأ افتتاح تلقائي.',
      'supplier_control_reconciliation_required' ||
      'supplier_position_history_requires_review' ||
      'monetary_journal_evidence_required' => 'توقفت العملية لعدم مطابقة الأدلة أو دفتر المورد؛ يلزم مراجعة التاريخ دون حذفه.',
      'purchase_reviewed_basis_changed' =>
        'تغير أساس المعاينة أو السعر أو الرصيد؛ أعد المعاينة قبل الحفظ.',
      'revaluation_has_no_difference' =>
        'لا يوجد فرق إعادة تقييم؛ لن ينشأ قيد صفري أو مصطنع.',
      'monetary_amount_invalid' => 'المبلغ غير صالح أو يتجاوز الذمة المتبقية.',
      'purchase_account_requires_configuration' ||
      'dedicated_fx_account_required' =>
        'يجب إعداد حساب تحليلي قائم مخصص لفروق العملة، يدعم العملة الوظيفية.',
      _ =>
        'تعذر اعتماد العملية. راجع السبب والصلاحيات والشركة والحساب والسعر والمبلغ. [$code]',
    };
  }

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(localDatabaseProvider).asData?.value;
    final user = ref.watch(sessionProvider).asData?.value;
    if (db == null ||
        user == null ||
        ref.watch(selectedCompanyProvider) != widget.company) {
      return const SizedBox.shrink();
    }
    final store = LocalEntityStore(db);
    Map<String, dynamic> position;
    try {
      position = PurchasePostingEngine(store)
          .supplierPosition(widget.company, widget.invoiceId);
    } catch (error) {
      return Text(_error(error));
    }
    final allowed = ref
        .read(localPurchasePostingRepositoryProvider)
        .canPostMonetary(widget.company, store, user.id);
    final base = '${position['functional_currency']}',
        currency = '${position['currency']}';
    final accounts = store.list('ledger_account').where((r) {
      final role = '${r['role']}';
      return (r['_company'] ?? r['company_id']) == widget.company &&
          r['account_type'] == 'asset' &&
          (r['is_active'] == true || r['is_active'] == 1) &&
          (r['is_posting'] == true || r['is_posting'] == 1) &&
          (role == 'cash_drawer' ||
              role.startsWith('bank_') ||
              role.startsWith('wallet_')) &&
          '${r['currencies'] ?? r['supported_currencies'] ?? r['currency'] ?? ''}'
              .split(RegExp(r'[^A-Z]+'))
              .contains(base);
    }).toList();
    final codes = accounts.map((r) => '${r['code']}').toList();
    final unique = codes
        .toSet()
        .where((code) => codes.where((c) => c == code).length == 1)
        .toSet();
    final events = store
        .list(PurchaseMonetaryPosition.eventType)
        .where(
          (r) =>
              r['company_id'] == widget.company &&
              r['invoice_id'] == widget.invoiceId,
        )
        .toList();
    return Card(
      child: ExpansionTile(
        title: const Text('القيمة الدفترية وسداد ذمة المورد'),
        subtitle: Text(
          'المتبقي: ${position['foreign_minor']} $currency · الدفترية: ${position['carrying_base_minor']} $base (وحدات صغرى)',
        ),
        childrenPadding: const EdgeInsets.all(12),
        children: [
          const Text(
            'السداد بالعملة الوظيفية أو من مركز نقد بنفس عملة الفاتورة. قيد واحد يحرر الذمة والنقد مرة واحدة؛ يظهر فرق كل أساس مستقلاً. المردود له مستنده المرتبط.',
          ),
          if (allowed && position['foreign_minor'] != 0) ...[
            DropdownButtonFormField<String>(
              initialValue: _kind,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'نوع العملية'),
              items: [
                const DropdownMenuItem(
                  value: 'settlement',
                  child: Text('سداد بالعملة الوظيفية'),
                ),
                if (currency != base)
                  const DropdownMenuItem(
                    value: 'settlement_foreign',
                    child: Text('سداد من مركز النقد الأجنبي'),
                  ),
                if (currency != base)
                  const DropdownMenuItem(
                    value: 'revaluation',
                    child: Text('إعادة تقييم الذمة الأجنبية'),
                  ),
              ],
              onChanged: _busy
                  ? null
                  : (value) => _change(() => _kind = value ?? 'settlement'),
            ),
            if (_kind.startsWith('settlement')) ...[
              TextField(
                controller: _amount,
                enabled: !_busy,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'المبلغ من ذمة المورد ($currency، وحدات طبيعية)',
                ),
                onChanged: (_) => _change(() {}),
              ),
              DropdownButtonFormField<String>(
                initialValue: unique.contains(_payment) ? _payment : null,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText:
                      'حساب الدفع (${_kind == 'settlement_foreign' ? currency : base})',
                ),
                items: [
                  for (final r in accounts)
                    if (unique.contains('${r['code']}'))
                      DropdownMenuItem(
                        value: '${r['code']}',
                        child: Text(
                          '${r['code']} · ${r['name_ar'] ?? r['name'] ?? ''}',
                        ),
                      ),
                ],
                onChanged: _busy ? null : (v) => _change(() => _payment = v),
              ),
            ],
            TextField(
              controller: _rate,
              enabled: !_busy,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'السعر المعتمد: 1 $currency = مقدار من $base',
                hintText: 'مثال: 1',
              ),
              onChanged: (_) => _change(() {}),
            ),
            TextField(
              controller: _reason,
              enabled: !_busy,
              maxLength: 1000,
              decoration: const InputDecoration(
                labelText: 'سبب السداد أو إعادة التقييم',
                hintText: '10 أحرف على الأقل؛ يُحفظ في دليل العملية',
              ),
              onChanged: (_) => _change(() {}),
            ),
            OutlinedButton(
              onPressed: _busy ? null : () => _preview(store, position),
              child: const Text('معاينة القيد والأرصدة'),
            ),
            if (_review != null) ...[
              Text(
                'المحرر من الدفترية: ${_review!['released_carrying_minor']} · المقابل بالسعر المعتمد: ${_review!['converted_minor']} $base\n'
                'فرق FX فقط: ${_review!['fx_difference_minor']} · حسابه: ${_review!['fx_account_code']}\n'
                'الدفترية المتبقية: ${_review!['remaining_carrying_minor']} $base',
              ),
              for (final line in (_review!['lines'] as List).whereType<Map>())
                ListTile(
                  title: Text('${line['account']}'),
                  subtitle: Text(
                    'مدين ${line['debit']} · دائن ${line['credit']} $base (وحدات صغرى)',
                  ),
                ),
              FilledButton(
                onPressed: _busy ? null : () => _post(store, user.id),
                child: Text(_busy ? 'جارٍ الحفظ…' : 'اعتماد القيد المعاين'),
              ),
            ],
          ],
          if (_message != null) Text(_message!),
          if (allowed && currency != base)
            SupplierFxCorrectionControls(
              key: ValueKey((widget.company, widget.invoiceId)),
              store: store,
              company: widget.company,
              invoiceId: widget.invoiceId,
              onChanged: () => setState(() {
                _review = null;
                _operationId = null;
              }),
            ),
          for (final e in events)
            ListTile(
              title: Text(
                '${e['kind']}'.startsWith('settlement')
                    ? 'سداد مورد'
                    : 'إعادة تقييم',
              ),
              subtitle: Text(
                'القيد: ${e['journal_id']}\nالفرق: ${e['fx_difference_minor']} $base · الحساب: ${e['fx_account_code']}\nالسبب: ${e['reason']}',
              ),
            ),
        ],
      ),
    );
  }
}
