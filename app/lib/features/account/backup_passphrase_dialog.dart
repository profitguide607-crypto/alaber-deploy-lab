import 'package:flutter/material.dart';

/// Portable-backup passphrase prompts. Returning null always means "cancelled":
/// no file is written and no data is replaced.
Future<String?> askExportPassphrase(BuildContext context) async {
  final controller = TextEditingController();
  var deviceOnly = true;
  final result = await showDialog<String>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (dialog, setLocal) => AlertDialog(
        title: const Text('حماية النسخة'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'بكلمة مرور: تُستعاد النسخة على أي جهاز أو بعد حذف التطبيق. '
              'بدون كلمة مرور: الاستعادة السريعة على هذا الجهاز فقط، وتصبح '
              'غير قابلة للفتح بعد إزالة التطبيق.',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 10),
            SwitchListTile(
              key: const Key('backup-passphrase-mode'),
              contentPadding: EdgeInsets.zero,
              value: !deviceOnly,
              onChanged: (value) => setLocal(() => deviceOnly = !value),
              title: const Text('كلمة مرور محمولة'),
            ),
            if (!deviceOnly)
              TextField(
                key: const Key('backup-passphrase-field'),
                controller: controller,
                obscureText: true,
                enabled: true,
                decoration: const InputDecoration(
                  labelText: 'كلمة المرور',
                  prefixIcon: Icon(Icons.key_outlined),
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
            key: const Key('backup-passphrase-cancel'),
            onPressed: () => Navigator.of(dialog).pop(),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            key: const Key('backup-passphrase-confirm'),
            onPressed: () =>
                Navigator.of(dialog)
                    .pop(deviceOnly ? '' : controller.text.trim()),
            child: const Text('متابعة'),
          ),
        ],
      ),
    ),
  );
  controller.dispose();
  if (result == null) return null;
  if (result.isEmpty) return '';
  if (result.length < 12) return null;
  return result;
}

Future<String?> askRestorePassphrase(
  BuildContext context, {
  String title = 'نسخة من جهاز آخر',
  String explanation = 'مفتاح هذه النسخة غير موجود في هذا الجهاز. إن حُفظت النسخة بكلمة مرور محمولة فاكتبها لإكمال الاستعادة.',
}) async {
  final controller = TextEditingController();
  final result = await showDialog<String>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(explanation, style: const TextStyle(fontSize: 13)),
          const SizedBox(height: 10),
          TextField(
            key: const Key('restore-passphrase-field'),
            controller: controller,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'كلمة المرور المحمولة',
              prefixIcon: Icon(Icons.key_outlined),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          key: const Key('restore-passphrase-cancel'),
          onPressed: () => Navigator.of(dialog).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          key: const Key('restore-passphrase-confirm'),
          onPressed: () => Navigator.of(
            dialog,
          ).pop(controller.text.trim().isEmpty ? null : controller.text.trim()),
          child: const Text('فتح النسخة'),
        ),
      ],
    ),
  );
  controller.dispose();
  return result == null || result.isEmpty ? null : result;
}
