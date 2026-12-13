import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:app/core/widgets/status_snack.dart';

/// Owner-supplied contact details. No inferred country code or external request.
/// Copying is explicit; this does not send messages or open a network service.
class DeveloperContactPanel extends StatelessWidget {
  const DeveloperContactPanel({required this.arabic, super.key});
  final bool arabic;
  static const email = 'yemenfast1@outlook.com';
  static const whatsapp = '777959787';
  static const contact = '780525269';

  Future<void> _copy(BuildContext context, String value) async {
    try {
      await Clipboard.setData(ClipboardData(text: value));
      if (!context.mounted) return;
      showAutoSnack(context, arabic ? 'تم النسخ' : 'Copied');
    } catch (_) {
      if (!context.mounted) return;
      showAutoSnack(context, arabic ? 'تعذر النسخ' : 'Unable to copy');
    }
  }

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            arabic ? 'التواصل مع المطور' : 'Developer contact',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          _row(
            context,
            email,
            Icons.alternate_email,
            arabic ? 'نسخ البريد الإلكتروني' : 'Copy email',
          ),
          _row(
            context,
            whatsapp,
            Icons.chat_outlined,
            arabic ? 'نسخ رقم واتساب' : 'Copy WhatsApp number',
            color: const Color(0xFF168448),
          ),
          _row(
            context,
            contact,
            Icons.contact_phone_outlined,
            arabic ? 'نسخ رقم التواصل' : 'Copy contact number',
          ),
        ],
      ),
    ),
  );

  Widget _row(
    BuildContext context,
    String value,
    IconData icon,
    String label, {
    Color? color,
  }) => Tooltip(
    message: label,
    child: Semantics(
      label: label,
      button: true,
      child: TextButton(
        onPressed: () => _copy(context, value),
        child: Row(
          children: [
            Icon(icon, color: color),
            const SizedBox(width: 12),
            Expanded(child: Text(value, textDirection: TextDirection.ltr)),
          ],
        ),
      ),
    ),
  );
}
