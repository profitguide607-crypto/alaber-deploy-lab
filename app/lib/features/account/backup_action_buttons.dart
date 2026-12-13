import 'package:flutter/material.dart';

/// Full-width buttons on compact screens keep Arabic words horizontal instead
/// of forcing each label into a half-width row. At large text scales stack too.
class BackupActionButtons extends StatelessWidget {
  const BackupActionButtons({
    super.key,
    required this.enabled,
    required this.onExport,
    required this.onImport,
  });
  final bool enabled;
  final VoidCallback onExport, onImport;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final export = OutlinedButton.icon(
        onPressed: enabled ? onExport : null,
        icon: const Icon(Icons.file_upload_outlined),
        label: const Text(
          'تصدير نسخة SQLite',
          maxLines: 2,
          textAlign: TextAlign.center,
        ),
      );
      final import = OutlinedButton.icon(
        onPressed: enabled ? onImport : null,
        icon: const Icon(Icons.file_download_outlined),
        label: const Text(
          'استيراد نسخة SQLite',
          maxLines: 2,
          textAlign: TextAlign.center,
        ),
      );
      if (bounds.maxWidth < 560 ||
          MediaQuery.textScalerOf(context).scale(16) > 22) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [export, const SizedBox(height: 12), import],
        );
      }
      return Row(
        children: [
          Expanded(child: export),
          const SizedBox(width: 12),
          Expanded(child: import),
        ],
      );
    },
  );
}

/// Called only after verified restore+flush+quarantine, outside maintenance.
Future<void> showVerifiedImportCompletion(BuildContext context) =>
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialog) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: const Text('تم الاستيراد بنجاح'),
          content: const Text(
            'اكتملت استعادة SQLite والصور المحلية بعد التحقق والحفظ. المزامنة الخارجية تبقى معلقة للمراجعة؛ لم تُنقل بيانات الدخول أو هوية الجهاز. اضغط موافق للخروج من شاشة الاستيراد.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialog).pop(),
              child: const Text('موافق'),
            ),
          ],
        ),
      ),
    );
