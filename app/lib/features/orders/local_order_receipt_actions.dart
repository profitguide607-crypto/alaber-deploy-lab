part of 'local_order_receipt.dart';

/// The receipt remains separate from the official invoice, with one preview entry.
class LocalOrderReceiptActions extends ConsumerStatefulWidget {
  const LocalOrderReceiptActions({required this.order, super.key});
  final Map<String, dynamic> order;
  @override
  ConsumerState<LocalOrderReceiptActions> createState() =>
      _LocalOrderReceiptActionsState();
}

class _LocalOrderReceiptActionsState
    extends ConsumerState<LocalOrderReceiptActions> {
  bool _busy = false;
  Future<void> _open() async {
    if (_busy) return;
    final source = widget.order;
    final order = (jsonDecode(jsonEncode(source)) as Map)
        .cast<String, dynamic>();
    final companyId = '${order['company_id'] ?? ''}'.trim();
    final current = pinDocumentRead(
      ref,
      () => mounted,
      expectedCompany: companyId,
    );
    bool allowed() => current() && identical(source, widget.order);
    setState(() => _busy = true);
    try {
      if (!allowed() || companyId.isEmpty) {
        throw StateError('company_identity_required');
      }
      final company = await ref
          .read(companyProfileRepositoryProvider)
          .get(companyId);
      if (!allowed()) return;
      final document = LocalOrderReceiptDocument.fromOrder({
        ...order,
        'company': company,
      });
      if (document.companyDisplayName.isEmpty) {
        throw StateError('company_identity_required');
      }
      final bytes = await document.toPdf();
      if (!mounted || !allowed()) return;
      await showGuardedDocumentPreview(
        context,
        bytes: bytes,
        title: 'إيصال الطلب غير الرسمي',
        fileName: 'local-order-${document.orderId}.pdf',
        isCurrent: allowed,
      );
    } catch (_) {
      if (mounted) {
        showAutoSnack(context, 'تعذر تجهيز الإيصال؛ راجع ملف الشركة والصلاحيات.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    key: ValueKey('preview-local-order-${widget.order['id']}'),
    onPressed: _busy ? null : _open,
    icon: const Icon(Icons.receipt_long_outlined),
    label: Text(
      _busy ? 'جارٍ تجهيز الإيصال…' : 'معاينة إيصال الطلب غير الرسمي',
    ),
  );
}
