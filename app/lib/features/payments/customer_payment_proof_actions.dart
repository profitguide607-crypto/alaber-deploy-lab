part of 'customer_payment_proof_section.dart';

// ignore_for_file: invalid_use_of_protected_member
extension _CustomerProofActions on _CustomerPaymentProofSectionState {
  Widget _notice(String text) => Card(
    child: Padding(padding: const EdgeInsets.all(16), child: Text(text)),
  );

  Widget _proofStatus(PaymentProof proof, List<CurrencyUnit> currencies) {
    final unit = currencies
        .where((item) => item.code == proof.currency)
        .firstOrNull;
    final amount =
        unit?.format(proof.amountMinor) ??
        '${proof.amountMinor} ${proof.currency}';
    final status = switch (proof.status) {
      'accepted' => _t('معتمد ومسجل', 'Approved and posted'),
      'rejected' => _t('مرفوض', 'Rejected'),
      _ => _t('قيد المراجعة', 'Pending review'),
    };
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        proof.status == 'accepted'
            ? Icons.check_circle_outline
            : proof.status == 'rejected'
            ? Icons.cancel_outlined
            : Icons.hourglass_empty,
      ),
      title: Text('$status · $amount'),
      subtitle: Text(
        proof.reviewReason?.isNotEmpty == true
            ? '${_t('السبب', 'Reason')}: ${proof.reviewReason}'
            : '${_t('المرجع', 'Reference')}: ${proof.reference}',
      ),
    );
  }

  Future<void> _submit(String methodId) async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _sending = true);
    try {
      final proof = await ref
          .read(paymentProofsRepositoryProvider)
          .submit(
            companyId: widget.companyId,
            invoiceId: widget.invoiceId,
            methodId: methodId,
            reference: _reference.text,
            amountMinor: !widget.localMode || _amount.text.trim().isEmpty
                ? null
                : FinancialNumbers.parseMinor(
                    _amount.text,
                    (ref.read(currenciesProvider).asData?.value ??
                                const <CurrencyUnit>[])
                            .where((u) => u.code == widget.currency)
                            .firstOrNull
                            ?.minorUnit ??
                        (widget.currency == 'YER' ? 0 : 2),
                  ),
            senderAccount: widget.localMode ? _sender.text : '',
            attachment: widget.localMode ? _attachment.text : '',
          );
      ref.invalidate(
        customerPaymentProofsProvider((widget.companyId, widget.invoiceId)),
      );
      if (mounted) {
        final unit =
            (ref.read(currenciesProvider).asData?.value ??
                    const <CurrencyUnit>[])
                .where((item) => item.code == proof.currency)
                .firstOrNull;
        final amount =
            unit?.format(proof.amountMinor) ??
            '${proof.amountMinor} ${proof.currency}';
        showAutoSnack(context, _t(
                'أُرسل الإثبات للمراجعة: $amount',
                'Proof submitted for review: $amount',
              ),);
        _reference.clear();
        _sender.clear();
        _attachment.clear();
        _amount.clear();
      }
    } catch (_) {
      if (mounted) {
        showAutoSnack(context, _t(
                'تعذر إرسال الإثبات. تحقق من الاتصال وحالة الفاتورة ثم أعد المحاولة.',
                'Could not submit proof. Check connection and invoice status, then retry.',
              ),);
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }
}
