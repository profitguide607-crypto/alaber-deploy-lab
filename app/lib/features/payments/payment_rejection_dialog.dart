import 'package:flutter/material.dart';

/// Only collects a reason. Financial review is a separate awaited repository
/// command. Controllers survive the exit transition; no business action here.
class PaymentRejectionDialog extends StatefulWidget {
  const PaymentRejectionDialog({super.key, required this.arabic});
  final bool arabic;
  @override
  State<PaymentRejectionDialog> createState() => _ReasonState();
}

class _ReasonState extends State<PaymentRejectionDialog> {
  final _reason = TextEditingController();
  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.arabic ? 'سبب الرفض' : 'Rejection reason'),
    content: TextField(
      controller: _reason,
      autofocus: true,
      minLines: 2,
      maxLines: 4,
      maxLength: 500,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        labelText: widget.arabic ? 'السبب (مطلوب)' : 'Reason (required)',
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(widget.arabic ? 'إلغاء' : 'Cancel'),
      ),
      FilledButton(
        onPressed: _reason.text.trim().length < 2
            ? null
            : () => Navigator.pop(context, _reason.text.trim()),
        child: Text(widget.arabic ? 'تأكيد الرفض' : 'Confirm rejection'),
      ),
    ],
  );
}
