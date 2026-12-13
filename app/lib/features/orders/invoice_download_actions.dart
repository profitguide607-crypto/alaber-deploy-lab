import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/printing/guarded_document_preview.dart';
import '../cart/commerce_repository.dart';
import '../purchasing/purchasing_repository.dart';
import 'package:app/core/widgets/status_snack.dart';

/// One entry point per official invoice; output actions exist only under its preview.
class InvoiceDownloadActions extends ConsumerStatefulWidget {
  const InvoiceDownloadActions({
    super.key,
    required this.companyId,
    required this.invoiceId,
    this.isPurchase = false,
  });
  final String companyId, invoiceId;
  final bool isPurchase;
  @override
  ConsumerState<InvoiceDownloadActions> createState() =>
      _InvoiceDownloadActionsState();
}

class _InvoiceDownloadActionsState
    extends ConsumerState<InvoiceDownloadActions> {
  bool _busy = false;
  Future<void> _open() async {
    if (_busy) return;
    final current = pinDocumentRead(
      ref,
      () => mounted,
      expectedCompany: widget.companyId,
    );
    final company = widget.companyId, id = widget.invoiceId;
    final purchase = widget.isPurchase;
    bool allowed() =>
        current() &&
        company == widget.companyId &&
        id == widget.invoiceId &&
        purchase == widget.isPurchase;
    setState(() => _busy = true);
    try {
      if (!allowed()) return;
      final bytes = purchase
          ? await ref.read(purchasingRepositoryProvider).invoicePdf(company, id)
          : await ref.read(commerceRepositoryProvider).invoicePdf(company, id);
      if (!mounted || !allowed()) return;
      await showGuardedDocumentPreview(
        context,
        bytes: bytes,
        title: purchase ? 'مستند المشتريات' : 'فاتورة المبيعات',
        fileName: '${purchase ? 'purchase' : 'invoice'}-$id.pdf',
        isCurrent: allowed,
      );
    } catch (_) {
      if (mounted) {
        showAutoSnack(context, 'تعذر فتح الفاتورة أو تغيرت الصلاحيات.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    key: ValueKey(
      'preview-${widget.isPurchase ? 'purchase' : 'official-invoice'}-${widget.invoiceId}',
    ),
    onPressed: _busy ? null : _open,
    icon: const Icon(Icons.picture_as_pdf_outlined),
    label: Text(
      _busy
          ? 'جارٍ التجهيز…'
          : (widget.isPurchase ? 'معاينة مستند المشتريات' : 'معاينة الفاتورة'),
    ),
  );
}
