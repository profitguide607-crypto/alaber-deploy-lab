import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_database_factory.dart';
import 'company_business_recovery_file.dart';

/// Explicit startup screen; the normal app (and its identity seeding) is not
/// mounted until the operator skips recovery or a verified import is durable.
class CompanyArchiveStartup extends StatefulWidget {
  const CompanyArchiveStartup({
    super.key,
    required this.database,
    required this.onContinue,
    this.pickFile,
    this.flush = flushLocalDatabase,
  });
  final LocalDatabase database;
  final VoidCallback onContinue;
  final Future<XFile?> Function()? pickFile;
  final Future<void> Function() flush;

  @override
  State<CompanyArchiveStartup> createState() => _CompanyArchiveStartupState();
}

class _CompanyArchiveStartupState extends State<CompanyArchiveStartup> {
  final company = TextEditingController();
  final fingerprint = TextEditingController();
  final password = TextEditingController();
  bool busy = false, committed = false;
  String? message;

  @override
  void dispose() {
    company.dispose();
    fingerprint.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> restore() async {
    if (busy) return;
    final id = company.text.trim(),
        digest = fingerprint.text.trim().toLowerCase();
    final secret = password.text;
    if (!committed &&
        (id.isEmpty ||
            !RegExp(r'^[a-f0-9]{64}$').hasMatch(digest) ||
            secret.length < 12)) {
      setState(
        () => message = 'أدخل معرّف الشركة وبصمة SHA-256 وكلمة مرور الملف.',
      );
      return;
    }
    setState(() {
      busy = true;
      message = null;
    });
    final db = widget.database;
    Object? lease;
    try {
      if (!committed) {
        final file =
            await (widget.pickFile?.call() ??
                openFile(
                  acceptedTypeGroups: const [
                    XTypeGroup(
                      label: 'AlABER company archive',
                      extensions: [CompanyBusinessRecoveryFile.extension],
                    ),
                  ],
                ));
        if (!mounted || file == null) return;
        if (await file.length() > CompanyBusinessRecoveryFile.maxFileBytes) {
          throw const FormatException('archive_size');
        }
        final bytes = await file.readAsBytes();
        if (!mounted) return;
        lease = db.beginMaintenance();
        await db.runMaintenanceWork(
          lease,
          () => const CompanyBusinessRecoveryFile().importIntoEmptyDatabase(
            db,
            id,
            bytes,
            secret,
            expectedFingerprint: digest,
            isCurrent: () => mounted && !db.isClosed,
          ),
        );
        committed = true;
      }
      await widget.flush();
      if (mounted) widget.onContinue();
    } catch (_) {
      if (mounted) {
        setState(
          () => message = committed
              ? 'أُدرجت السجلات محليًا لكن لم يتأكد الحفظ الدائم. أعد محاولة الحفظ.'
              : 'رُفض الاستيراد. تحقق من الشركة والبصمة وكلمة المرور واكتمال الملف.',
        );
      }
    } finally {
      if (lease != null) db.endMaintenance(lease);
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('استرداد شركة قبل التهيئة')),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'لقاعدة فارغة فقط. يُستعاد نطاق الأرشيف المدعوم وتبقى المزامنة معلّقة للمراجعة.',
            ),
            TextField(
              controller: company,
              enabled: !busy && !committed,
              decoration: const InputDecoration(labelText: 'معرّف الشركة'),
            ),
            TextField(
              controller: fingerprint,
              enabled: !busy && !committed,
              decoration: const InputDecoration(labelText: 'بصمة SHA-256'),
            ),
            TextField(
              controller: password,
              obscureText: true,
              enabled: !busy && !committed,
              decoration: const InputDecoration(labelText: 'كلمة مرور الملف'),
            ),
            if (message != null) Text(message!),
            FilledButton(
              onPressed: busy ? null : restore,
              child: Text(
                committed ? 'إعادة محاولة الحفظ' : 'اختيار الملف واسترداده',
              ),
            ),
            TextButton(
              onPressed: busy || committed ? null : widget.onContinue,
              child: const Text('متابعة دون استرداد'),
            ),
          ],
        ),
      ),
    ),
  );
}
