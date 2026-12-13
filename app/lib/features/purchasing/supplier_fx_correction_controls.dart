import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_entity_store.dart';
import '../../core/session/session_providers.dart';
import 'local_purchase_posting_repository.dart';
import 'purchase_posting.dart';

/// Inline amendment review in the existing invoice. Never resubmits a payment.
class SupplierFxCorrectionControls extends ConsumerStatefulWidget {
  const SupplierFxCorrectionControls({
    super.key,
    required this.store,
    required this.company,
    required this.invoiceId,
    required this.onChanged,
  });
  final LocalEntityStore store;
  final String company, invoiceId;
  final VoidCallback onChanged;
  @override
  ConsumerState<SupplierFxCorrectionControls> createState() =>
      _CorrectionState();
}

class _CorrectionState extends ConsumerState<SupplierFxCorrectionControls> {
  final _reason = TextEditingController();
  Map<String, dynamic>? _preview;
  String? _message;
  bool _busy = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant SupplierFxCorrectionControls oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.company != widget.company ||
        oldWidget.invoiceId != widget.invoiceId ||
        !identical(oldWidget.store.database, widget.store.database)) {
      _preview = null;
      _message = null;
      _reason.clear();
    }
  }

  void _review() {
    try {
      final actor = ref.read(sessionProvider).asData?.value;
      if (actor == null ||
          !ref
              .read(localPurchasePostingRepositoryProvider)
              .canPostMonetary(widget.company, widget.store, actor.id)) {
        throw StateError('permission_denied');
      }
      if (_reason.text.trim().length < 10) {
        throw StateError('monetary_reason_required');
      }
      final plan = PurchasePostingEngine(widget.store)
          .previewSupplierFxCorrection(
            company: widget.company,
            invoiceId: widget.invoiceId,
            at: DateTime.now().toUtc(),
          );
      setState(() {
        _preview = plan;
        _message = null;
      });
    } catch (e) {
      setState(() {
        _preview = null;
        _message = _explain(e);
      });
    }
  }

  String _explain(Object e) {
    final code = e is StateError ? e.message : '$e';
    return switch (code) {
      'supplier_fx_no_historical_correction' => 'لا توجد إعادة تصنيف تاريخية غير معالجة لهذه الفاتورة؛ لن ينشأ قيد صفري.',
      'supplier_prior_year_unrealized_requires_rollforward' => 'الفرق من سنة مالية سابقة؛ يلزم إكمال الإقفال والانتقال أولاً. لم يتغير التاريخ أو القيد.',
      'accounting_period_closed' =>
        'الفترة مغلقة؛ لم يُرحّل أي قيد ولم يُفتح القفل.',
      'purchase_reviewed_basis_changed' =>
        'تغير دليل العملية؛ أعد المعاينة قبل الاعتماد.',
      'monetary_reason_required' => 'أدخل سبب المراجعة في عشرة أحرف على الأقل.',
      _ => 'تعذرت المراجعة دون تعديل المستندات. [$code]',
    };
  }

  Future<void> _post() async {
    final plan = _preview, actor = ref.read(sessionProvider).asData?.value;
    if (_busy || plan == null || actor == null) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(localPurchasePostingRepositoryProvider)
          .postSupplierFxCorrection(
            company: widget.company,
            store: widget.store,
            actor: actor.id,
            invoiceId: widget.invoiceId,
            reason: _reason.text,
            reviewed: plan,
          );
      if (!mounted) return;
      setState(() {
        _preview = null;
        _message = 'حُفظ مستند إعادة التصنيف المرتبط. لم يُكرر السداد أو يتغير أصل القيد. يلزم فحص التقارير لقبول الحالة.';
      });
      widget.onChanged();
    } catch (e) {
      if (mounted) setState(() => _message = _explain(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final actor = ref.watch(sessionProvider).asData?.value;
    if (actor == null ||
        !ref
            .read(localPurchasePostingRepositoryProvider)
            .canPostMonetary(widget.company, widget.store, actor.id)) {
      return const SizedBox.shrink();
    }
    final plan = _preview;
    return ExpansionTile(
      title: const Text('مراجعة فرق السداد التاريخي بعد إعادة التقييم'),
      subtitle: const Text(
        'إعادة تصنيف مرتبطة — لا إعادة سداد أو تغيير للمخزون والذمة',
      ),
      childrenPadding: const EdgeInsets.all(12),
      children: [
        const Text(
          'تتحقق المعاينة من سلسلة المستندات والقيود أولاً، ثم تعرض الفرق المحقق غير المعاد تصنيفه. كل مصدر يُعالج مرة واحدة بقيد مستقل في فترة مفتوحة من السنة نفسها؛ الانتقال بين السنوات لا يُتجاوز.',
        ),
        TextField(
          controller: _reason,
          enabled: !_busy,
          maxLength: 1000,
          decoration: const InputDecoration(
            labelText: 'سبب مراجعة فرق السداد التاريخي',
          ),
          onChanged: (_) => setState(() {
            _preview = null;
            _message = null;
          }),
        ),
        OutlinedButton(
          onPressed: _busy ? null : _review,
          child: const Text('معاينة إعادة التصنيف التاريخي'),
        ),
        if (plan != null) ...[
          SelectableText(
            'السداد المصدر: ${plan['source_event_id']}\nالفرق الموقع: ${plan['released_loss_minor']} (وحدات صغرى)\nالتاريخ: ${plan['at']}',
          ),
          for (final l
              in ((plan['journal'] as Map)['lines'] as List).cast<Map>())
            ListTile(
              title: Text('${l['account']}'),
              subtitle: Text('مدين ${l['debit']} · دائن ${l['credit']}'),
            ),
          FilledButton(
            onPressed: _busy ? null : _post,
            child: Text(
              _busy ? 'جارٍ الحفظ…' : 'اعتماد إعادة التصنيف المعاينة',
            ),
          ),
        ],
        if (_message != null) SelectableText(_message!),
      ],
    );
  }
}
