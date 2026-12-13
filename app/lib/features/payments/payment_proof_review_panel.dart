import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/routing/app_preferences.dart';
import '../catalog/catalog_repository.dart';
import 'payment_proofs_repository.dart';
import '../catalog/catalog_image_view.dart';
import 'transfer_arrival_dialog.dart';
import '../../core/session/session_providers.dart';
import '../../core/widgets/metadata_context.dart';
import '../../core/database/local_database.dart';
import 'payment_review_acknowledgement.dart';
import 'payment_rejection_dialog.dart';
import 'package:app/core/widgets/status_snack.dart';

class PaymentProofReviewPanel extends ConsumerStatefulWidget {
  const PaymentProofReviewPanel({
    required this.companyId,
    this.onReviewed,
    super.key,
  });

  final String companyId;
  final VoidCallback? onReviewed;

  @override
  ConsumerState<PaymentProofReviewPanel> createState() =>
      _PaymentProofReviewPanelState();
}

class _PaymentProofReviewPanelState
    extends ConsumerState<PaymentProofReviewPanel> {
  final Set<String> _busy = {};
  final Set<String> _reviewRequired = {};

  String _proofKey(PaymentProof p) => '${widget.companyId}:${p.id}';
  bool get _arabic => ref.read(localeProvider).languageCode == 'ar';
  String _t(String ar, String en) => _arabic ? ar : en;

  @override
  Widget build(BuildContext context) {
    ref.watch(localeProvider);
    final currencies =
        ref.watch(currenciesProvider).asData?.value ?? const <CurrencyUnit>[];
    final queue = ref.watch(pendingPaymentProofsProvider(widget.companyId));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _t('إثباتات الدفع المعلقة', 'Pending payment proofs'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: _t('تحديث', 'Refresh'),
                  onPressed: () => ref.invalidate(
                    pendingPaymentProofsProvider(widget.companyId),
                  ),
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            queue.when(
              loading: () => const LinearProgressIndicator(),
              error: (_, _) => TextButton(
                onPressed: () => ref.invalidate(
                  pendingPaymentProofsProvider(widget.companyId),
                ),
                child: Text(
                  _t(
                    'تعذر تحميل الإثباتات؛ أعد المحاولة',
                    'Could not load proofs; retry',
                  ),
                ),
              ),
              data: (proofs) => proofs.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Text(
                        _t('لا توجد إثباتات معلقة.', 'No pending proofs.'),
                      ),
                    )
                  : Column(
                      children: [
                        for (final proof in proofs)
                          _proofCard(proof, currencies),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _proofCard(PaymentProof proof, List<CurrencyUnit> currencies) {
    final unit = currencies
        .where((item) => item.code == proof.currency)
        .firstOrNull;
    final amount =
        unit?.format(proof.amountMinor) ??
        '${proof.amountMinor} ${proof.currency}';
    return Card(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${_t('الفاتورة', 'Invoice')}: ${proof.invoiceId}',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            Text('${_t('العميل', 'Customer')}: ${proof.customerId}'),
            if (proof.senderAccount.isNotEmpty)
              Text('حساب المرسل: ${proof.senderAccount}'),
            if (proof.attachment.isNotEmpty)
              SizedBox(
                height: 180,
                child: CatalogImageView(
                  url: proof.attachment,
                  fallback: const Icon(Icons.broken_image_outlined),
                  fit: BoxFit.contain,
                  semanticLabel: 'إشعار العميل وليس إثبات وصول مالي',
                ),
              ),
            Text('${_t('الطريقة', 'Method')}: ${proof.methodLabel}'),
            Text('${_t('المبلغ', 'Amount')}: $amount'),
            SelectableText(
              '${_t('الحساب المحاسبي المستفيد', 'Receiving ledger account')}: ${proof.destinationAccount.isEmpty ? _t('غير متاح — أعد التحميل', 'Unavailable — reload') : proof.destinationAccount}',
            ),
            Text(
              '${_t('مرجع التحويل', 'Transfer reference')}: ${proof.reference}',
            ),
            if (proof.submittedAt != null) Text(proof.submittedAt!),
            if (_reviewRequired.contains(_proofKey(proof)))
              const Text(
                'نتيجة المراجعة تحتاج التحقق من السجل الأصلي والسند المرتبط؛ لم يُفعّل إرسال بديل.',
              ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed:
                      _busy.isNotEmpty ||
                          _reviewRequired.contains(_proofKey(proof)) ||
                          proof.destinationAccount.isEmpty
                      ? null
                      : () => _review(proof, 'accepted'),
                  icon: const Icon(Icons.check_circle_outline),
                  label: Text(
                    _t('قبول وتسجيل الإيصال', 'Approve and post receipt'),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed:
                      _busy.isNotEmpty ||
                          _reviewRequired.contains(_proofKey(proof))
                      ? null
                      : () => _review(proof, 'rejected'),
                  icon: const Icon(Icons.cancel_outlined),
                  label: Text(_t('رفض', 'Reject')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _review(PaymentProof proof, String decision) async {
    if (_busy.isNotEmpty || _reviewRequired.contains(_proofKey(proof))) return;
    final attemptKey = _proofKey(proof);
    final company = widget.companyId,
        actor = ref.read(sessionProvider).asData?.value;
    final repository = ref.read(paymentProofsRepositoryProvider);
    final pinned = pinMetadataContext(ref, company);
    bool current() =>
        mounted &&
        pinned() &&
        widget.companyId == company &&
        !ref.read(sessionProvider).isLoading &&
        !ref.read(localDatabaseProvider).isLoading &&
        actor?.hasPermissionFor(company, 'payments:write') == true &&
        identical(repository, ref.read(paymentProofsRepositoryProvider));
    if (!current()) return;
    var submitted = false;
    setState(() => _busy.add(attemptKey));
    try {
      String? reason, receivedReference;
      if (decision == 'accepted') {
        if (proof.destinationAccount.isEmpty) return;
        receivedReference = await showDialog<String>(
          context: context,
          builder: (_) =>
              TransferArrivalDialog(destination: proof.destinationAccount),
        );
        if (receivedReference == null) return;
      } else {
        reason = await _rejectionReason();
        if (reason == null) return;
      }
      if (!current()) return;
      submitted = true;
      final result = await repository.review(
        companyId: company,
        proofId: proof.id,
        decision: decision,
        reason: reason,
        verifiedReceived: decision == 'accepted',
        receivedReference: receivedReference ?? '',
        expected: PaymentReviewExpectation(
          proofId: proof.id,
          invoiceId: proof.invoiceId,
          customerId: proof.customerId,
          amountMinor: proof.amountMinor,
          currency: proof.currency,
          submittedBy: proof.submittedBy,
          method: proof.transferType,
          methodId: proof.methodId,
          remoteBankId: proof.remoteBankId,
          remoteWalletId: proof.remoteWalletId,
          destinationType: proof.destinationType,
          destinationId: proof.destinationId,
        ),
      );
      if (!mounted || !current()) {
        _reviewRequired.add(attemptKey);
        return;
      }
      if (result.decision != decision ||
          result.proofId != proof.id ||
          (decision == 'accepted' && !result.receiptConfirmed)) {
        throw StateError('payment_receipt_not_confirmed');
      }
      ref.invalidate(pendingPaymentProofsProvider(company));
      widget.onReviewed?.call();
      showAutoSnack(context, decision == 'accepted'
                ? _t(
                    'اعتُمد التحقق وسُجل سند التحصيل المرتبط.',
                    'Verification approved and linked receipt posted.',
                  )
                : _t('رُفض الإثبات.', 'Proof rejected.'),);
    } catch (_) {
      if (submitted) _reviewRequired.add(attemptKey);
      if (mounted && company == widget.companyId) {
        showAutoSnack(context, _t(
                'تعذر اعتماد التحقق؛ راجع الحساب والمرجع والصلاحية والرصيد، ولا تكرر التحصيل يدوياً.',
                'Verification failed; review account, reference, permission and balance. Do not repeat collection manually.',
              ),);
      }
    } finally {
      if (submitted && !current()) _reviewRequired.add(attemptKey);
      if (mounted) setState(() => _busy.remove(attemptKey));
    }
  }

  Future<String?> _rejectionReason() => showDialog<String>(
    context: context,
    builder: (_) => PaymentRejectionDialog(arabic: _arabic),
  );
}
