import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/formatting/financial_numbers.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../purchasing/local_purchase_posting_repository.dart';
import '../purchasing/purchase_posting.dart';
import 'currency_settings_models.dart';

class ForeignCashPanel extends ConsumerStatefulWidget {
  const ForeignCashPanel({super.key, required this.company});
  final String company;
  @override
  ConsumerState<ForeignCashPanel> createState() => _ForeignCashPanelState();
}

class _ForeignCashPanelState extends ConsumerState<ForeignCashPanel> {
  final _from = TextEditingController(),
      _to = TextEditingController(),
      _rate = TextEditingController(),
      _reference = TextEditingController(),
      _reason = TextEditingController();
  String _kind = 'exchange';
  String? _fromAccount, _toAccount, _fromCurrency, _toCurrency, _id, _message;
  Map<String, dynamic>? _review;
  final _diagnostic = TextEditingController();
  bool _busy = false;
  @override
  void dispose() {
    for (final c in [_from, _to, _rate, _reference, _reason]) {
      c.dispose();
    }
    _diagnostic.dispose();
    super.dispose();
  }

  void _changed(VoidCallback change) => setState(() {
    change();
    _review = null;
    _id = null;
    _message = null;
    _diagnostic.clear();
  });
  int _amount(LocalEntityStore store, String? currency, String value) {
    final rows = store
        .list('currency')
        .where((r) => (r['code'] ?? r['id']) == currency)
        .toList();
    if (rows.length != 1 || rows.single['minor_unit'] is! int) {
      throw StateError('currency_precision_required');
    }
    return FinancialNumbers.parseMinor(value, rows.single['minor_unit'] as int);
  }

  void _preview(LocalEntityStore store, Map<String, dynamic> state) {
    try {
      if (_reason.text.trim().length < 10 || _reference.text.trim().isEmpty) {
        throw StateError('cash_identity_reference_reason_required');
      }
      final source = _fromCurrency ?? '${state['functional_currency']}';
      final amount = _kind == 'revaluation'
          ? ((state['positions'] as Map).values.whereType<Map>().singleWhere(
                  (r) =>
                      r['account'] == _fromAccount && r['currency'] == source,
                )['quantity_minor']
                as int)
          : _amount(store, source, _from.text);
      final plan = PurchasePostingEngine(store).previewCash(
        company: widget.company,
        kind: _kind,
        fromAccount: _fromAccount ?? '',
        fromCurrency: source,
        fromMinor: amount,
        toAccount: _kind == 'revaluation' ? '' : _toAccount ?? '',
        toCurrency: _toCurrency ?? '${state['functional_currency']}',
        toMinor: _kind == 'exchange'
            ? _amount(
                store,
                _toCurrency ?? '${state['functional_currency']}',
                _to.text,
              )
            : 0,
        toRateMicro: CurrencyRateValue.fromDecimal(
          FinancialNumbers.normalize(_rate.text),
        ).micro,
        at: DateTime.now().toUtc(),
      );
      setState(() {
        _review = plan;
        _message = null;
        _diagnostic.text = const JsonEncoder.withIndent('  ').convert({
          ...?plan['validation_evidence'] as Map<String, dynamic>?,
          'reference': _reference.text.trim(),
          'authorization_at_preview': ref
              .read(localPurchasePostingRepositoryProvider)
              .canPostMonetary(
                widget.company,
                store,
                ref.read(sessionProvider).asData!.value!.id,
              ),
        });
        _id = 'cash-${DateTime.now().microsecondsSinceEpoch}';
      });
    } catch (error) {
      setState(() {
        _review = null;
        _message = _error(error);
        _diagnostic.text = const JsonEncoder.withIndent('  ').convert({
          if (error is CashPreviewRejection) ...error.evidence,
          'reference': _reference.text.trim(),
          'error_code': error is StateError
              ? error.message
              : 'input_format_invalid',
          'authorization_at_preview': ref
              .read(localPurchasePostingRepositoryProvider)
              .canPostMonetary(
                widget.company,
                store,
                ref.read(sessionProvider).asData!.value!.id,
              ),
        });
      });
    }
  }

  Future<void> _post(LocalEntityStore store, String actor) async {
    if (_busy || _review == null || _id == null) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(localPurchasePostingRepositoryProvider)
          .postCash(
            company: widget.company,
            store: store,
            actor: actor,
            operationId: _id!,
            reference: _reference.text,
            reason: _reason.text,
            reviewed: _review!,
          );
      if (mounted) {
        setState(() {
          _review = null;
          _id = null;
          _message = 'تم حفظ سند النقد وقيده ودليل كميته وقيمته الدفترية.';
        });
      }
    } catch (error) {
      if (mounted) setState(() => _message = _error(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _error(Object error) {
    final code = error is StateError ? error.message : 'invalid_input';
    return switch (code) {
      'cash_funds_insufficient' =>
        error is CashPreviewRejection
            ? 'رفض المعاينة: الرصيد المتاح ${(error.evidence['funds'] as Map?)?['available_currency_minor']}؛ المطلوب ${(error.evidence['request'] as Map?)?['from_minor']} وحدة صغرى. السبب: cash_funds_insufficient. لم يُنشأ قيد.'
            : 'الرصيد المثبت غير كافٍ: cash_funds_insufficient.',
      'foreign_cash_insufficient' =>
        'كمية النقد الأجنبي المتبقية غير كافية: foreign_cash_insufficient.',
      'purchase_amount_out_of_range' => 'قيمة خارج النطاق المسموح وليست رسالة نقص رصيد: purchase_amount_out_of_range.',
      'accounting_period_closed' =>
        'الفترة المحاسبية مقفلة؛ لا يمكن ترحيل السند فيها.',
      'purchase_reviewed_basis_changed' =>
        'تغير الرصيد أو السعر أو الأساس بعد المعاينة؛ أعد المعاينة.',
      'cash_expense_account_required' => 'اختر حساب مصروف تحليلياً مخصصاً لهذا الصرف، لا حساب مخزون أو مورد أو فروق.',
      _ =>
        'تعذر حفظ سند النقد. راجع الحساب والعملات والسعر المعتمد والمرجع والصلاحيات. [$code]',
    };
  }

  @override
  Widget build(BuildContext context) {
    final database = ref.watch(localDatabaseProvider).asData?.value;
    final user = ref.watch(sessionProvider).asData?.value;
    if (database == null ||
        user == null ||
        ref.watch(selectedCompanyProvider) != widget.company) {
      return const SizedBox.shrink();
    }
    final store = LocalEntityStore(database),
        engine = PurchasePostingEngine(LocalEntityStore(database));
    final company = store.get('company', widget.company);
    if (company?['local_only'] != true && company?['local_only'] != 1) {
      return const SizedBox.shrink();
    }
    Map<String, dynamic> state;
    try {
      state = engine.cashPositions(widget.company);
    } catch (error) {
      return Text(_error(error));
    }
    final base = '${state['functional_currency']}';
    final accounts = store
        .list('ledger_account')
        .where(
          (r) =>
              (r['_company'] ?? r['company_id']) == widget.company &&
              (r['is_active'] == true || r['is_active'] == 1) &&
              (r['is_posting'] == true || r['is_posting'] == 1),
        )
        .toList();
    final cash = accounts
        .where(
          (r) =>
              r['account_type'] == 'asset' &&
              (r['role'] == 'cash_drawer' ||
                  '${r['role']}'.startsWith('bank_') ||
                  '${r['role']}'.startsWith('wallet_')),
        )
        .toList();
    final targets = _kind == 'disbursement'
        ? accounts
              .where(
                (r) =>
                    r['account_type'] == 'expense' &&
                    ('${r['role'] ?? ''}'.isEmpty ||
                        '${r['role']}'.startsWith('opex_')),
              )
              .toList()
        : cash;
    final currencies =
        store
            .list('currency')
            .where((r) => r['is_active'] != false && r['is_active'] != 0)
            .map((r) => '${r['code'] ?? r['id']}')
            .toSet()
            .toList()
          ..sort();
    final allowed = ref
        .read(localPurchasePostingRepositoryProvider)
        .canPostMonetary(widget.company, store, user.id);
    return Card(
      child: ExpansionTile(
        title: const Text('المراكز النقدية الأجنبية والصرف والتحويل'),
        childrenPadding: const EdgeInsets.all(16),
        children: [
          const Text(
            'الاقتناء من رصيد نقدي مثبت فقط؛ لا أرصدة افتتاحية افتراضية. الأرقام في الحقول بوحدات العملة الطبيعية. التحويل يمثل المبلغين الفعليين في السند، ولا يشمل رسوماً غير مسجلة.',
          ),
          for (final row in (state['positions'] as Map).values.whereType<Map>())
            ListTile(
              title: Text('${row['account']} · ${row['currency']}'),
              subtitle: Text(
                'الكمية: ${row['quantity_minor']} · الدفترية: ${row['carrying_minor']} $base (وحدات صغرى)',
              ),
            ),
          if (allowed) ...[
            DropdownButtonFormField<String>(
              initialValue: _kind,
              decoration: const InputDecoration(
                labelText: 'عملية النقد الأجنبي',
              ),
              items: const [
                DropdownMenuItem(
                  value: 'exchange',
                  child: Text('اقتناء / تحويل عملة'),
                ),
                DropdownMenuItem(
                  value: 'disbursement',
                  child: Text('سند صرف مصروف'),
                ),
                DropdownMenuItem(
                  value: 'revaluation',
                  child: Text('إعادة تقييم مركز نقدي'),
                ),
              ],
              onChanged: _busy
                  ? null
                  : (v) => _changed(() {
                      _kind = v ?? 'exchange';
                      _toAccount = null;
                    }),
            ),
            _accountPicker(
              'حساب النقد المصدر',
              _fromAccount,
              cash,
              (v) => _fromAccount = v,
            ),
            _currencyPicker(
              'عملة النقد المصدر',
              _fromCurrency ?? base,
              currencies,
              (v) => _fromCurrency = v,
            ),
            if (_kind != 'revaluation')
              _field(_from, 'المبلغ المصروف من المصدر'),
            if (_kind != 'revaluation')
              _accountPicker(
                _kind == 'exchange' ? 'حساب النقد المستلم' : 'حساب المصروف',
                _toAccount,
                targets,
                (v) => _toAccount = v,
              ),
            if (_kind == 'exchange') ...[
              _currencyPicker(
                'عملة النقد المستلم',
                _toCurrency ?? base,
                currencies,
                (v) => _toCurrency = v,
              ),
              _field(_to, 'المبلغ المستلم فعلياً'),
            ],
            _field(
              _rate,
              _kind == 'exchange'
                  ? 'سعر عملة النقد المستلم مقابل العملة الوظيفية'
                  : 'سعر عملة المصدر مقابل العملة الوظيفية',
            ),
            _field(_reference, 'مرجع سند الاقتناء / التحويل / الصرف'),
            _field(_reason, 'سبب العملية (10 أحرف على الأقل)'),
            OutlinedButton(
              onPressed: _busy ? null : () => _preview(store, state),
              child: const Text('معاينة سند النقد والدفترية'),
            ),
            if (state['sequence'] != 0)
              OutlinedButton(
                onPressed: _busy
                    ? null
                    : () {
                        try {
                          if (_reference.text.trim().isEmpty ||
                              _reason.text.trim().length < 10) {
                            throw StateError(
                              'cash_identity_reference_reason_required',
                            );
                          }
                          final plan = engine.previewCashReversal(
                            widget.company,
                            DateTime.now().toUtc(),
                          );
                          setState(() {
                            _review = plan;
                            _id =
                                'cash-reverse-${DateTime.now().microsecondsSinceEpoch}';
                            _message = null;
                          });
                        } catch (error) {
                          setState(() => _message = _error(error));
                        }
                      },
                child: const Text('معاينة عكس آخر سند نقد'),
              ),
            if (_review != null) ...[
              Text(
                'فرق الصرف المحقق/غير المحقق: ${_review!['fx_gain_minor']} $base · الحساب: ${_review!['fx_account_code']} · إعادة تصنيف: ${_review!['reclassified_gain_minor']} (وحدات صغرى)',
              ),
              for (final line in (_review!['lines'] as List).whereType<Map>())
                ListTile(
                  title: Text('${line['account']}'),
                  subtitle: Text(
                    'مدين ${line['debit']} · دائن ${line['credit']} $base',
                  ),
                ),
              FilledButton(
                onPressed: _busy ? null : () => _post(store, user.id),
                child: Text(_busy ? 'جارٍ الحفظ…' : 'اعتماد سند النقد المعاين'),
              ),
            ],
          ],
          if (_message != null) Text(_message!),
          if (_diagnostic.text.isNotEmpty)
            TextField(
              controller: _diagnostic,
              textDirection: TextDirection.ltr,
              readOnly: true,
              minLines: 4,
              maxLines: 12,
              decoration: const InputDecoration(
                labelText: 'سجل طلب المعاينة ونتيجة التحقق',
              ),
            ),

          for (final row
              in store
                  .list(ForeignCashPosition.eventType)
                  .where((r) => r['company_id'] == widget.company))
            ListTile(
              title: Text('${row['kind']} · ${row['reference']}'),
              subtitle: Text('القيد: ${row['id']}\nالسبب: ${row['reason']}'),
            ),
        ],
      ),
    );
  }

  Widget _field(TextEditingController controller, String label) => TextField(
    controller: controller,
    enabled: !_busy,
    decoration: InputDecoration(labelText: label),
    onChanged: (_) => _changed(() {}),
  );
  Widget _accountPicker(
    String label,
    String? value,
    List<Map<String, dynamic>> rows,
    void Function(String?) change,
  ) {
    final codes = rows.map((r) => '${r['code']}').toList();
    final unique = codes
        .where((c) => codes.where((d) => c == d).length == 1)
        .toSet();
    return DropdownButtonFormField<String>(
      initialValue: unique.contains(value) ? value : null,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final row in rows)
          if (unique.contains('${row['code']}'))
            DropdownMenuItem(
              value: '${row['code']}',
              child: Text(
                '${row['code']} · ${row['name_ar'] ?? row['name'] ?? ''}',
              ),
            ),
      ],
      onChanged: _busy ? null : (v) => _changed(() => change(v)),
    );
  }

  Widget _currencyPicker(
    String label,
    String value,
    List<String> codes,
    void Function(String?) change,
  ) => DropdownButtonFormField<String>(
    initialValue: codes.contains(value) ? value : null,
    decoration: InputDecoration(labelText: label),
    items: [
      for (final code in codes)
        DropdownMenuItem(value: code, child: Text(code)),
    ],
    onChanged: _busy ? null : (v) => _changed(() => change(v)),
  );
}
