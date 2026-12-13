part of 'local_data_management_screen.dart';

extension _CompanyBusinessRecoveryActions on _LocalDataManagementScreenState {
  Future<void> _companyRecoveryFile(
    LocalDatabase db,
    String company, {
    required bool recover,
    bool missingTarget = false,
    bool portable = false,
  }) async {
    final result = await _maintenance<int?>(db, () async {
      const service = CompanyBusinessRecoveryFile();
      const extension = CompanyBusinessRecoveryFile.extension;
      final owner = _requireOwner(db);
      final row = LocalEntityStore(db).get('company', company);
      final initialSelection = ref.read(selectedCompanyProvider);
      bool targetValid() => missingTarget
          ? recover && db.missingWitnessedCompanyIds().contains(company)
          : initialSelection == company && row?['local_only'] == true;
      if (!targetValid()) return null;
      final label = '${row?['name_ar'] ?? company}';
      bool current() =>
          mounted &&
          ref.read(selectedCompanyProvider) == initialSelection &&
          targetValid() &&
          identical(db, ref.read(localDatabaseProvider).asData?.value) &&
          _requireOwner(db).id == owner.id;
      Future<Uint8List?> choose() async {
        final file = await openFile(
          acceptedTypeGroups: const [
            XTypeGroup(
              label: 'Encrypted company recovery file',
              extensions: [extension],
            ),
          ],
        );
        if (file == null || !current()) return null;
        if (await file.length() > CompanyBusinessRecoveryFile.maxFileBytes) {
          throw const FormatException('company_recovery_file_too_large');
        }
        return file.readAsBytes();
      }

      if (!current()) return null;
      final password = await askRestorePassphrase(
        context,
        title: recover ? 'فتح ملف استرداد $label' : 'تشفير ملف استرداد $label',
        explanation: portable
            ? 'أدخل كلمة مرور الملف (12 حرفًا على الأقل). للاستيراد عند الإقلاع في قاعدة فارغة فقط، وضمن أنواع البيانات المدعومة.'
            : 'أدخل كلمة مرور الملف (12 حرفًا على الأقل). يعمل استرداد السجلات المفقودة على التثبيت نفسه فقط.',
      );
      if (password == null || !current()) return null;
      if (!recover) {
        db.deviceId();
        final Uint8List bytes;
        try {
          bytes = await service.export(
            db,
            company,
            password,
            portable: portable,
          );
        } on StateError catch (error) {
          if (portable &&
              const {
                'company_archive_transaction_dependency_missing',
                'company_archive_purchase_evidence_missing',
                'company_archive_stock_dependency_missing',
                'company_archive_external_media_requires_review',
              }.contains(error.message)) {
            if (current()) {
              _message(
                'لم يُحفظ الملف: توجد مراجع أعمال مفقودة أو وسائط غير مضمنة.',
              );
            }
            return null;
          }
          rethrow;
        }
        if (!current()) return null;
        final saved = await _saveSnapshotFile(
          bytes,
          'company-recovery-${DateTime.now().millisecondsSinceEpoch}.$extension',
          extension: extension,
        );
        if (!saved || !current()) return null;
        if (!mounted) return null;
        final verify = await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
            title: const Text('توثيق ملف الاسترداد'),
            content: const Text(
              'بعد اكتمال التنزيل، اختر الملف المحفوظ للتحقق منه. دون هذا التحقق لا يمكن استخدامه للاسترداد.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: const Text('اختيار الملف المحفوظ'),
              ),
            ],
          ),
        );
        if (verify != true || !current()) return null;
        final readback = await choose();
        if (readback == null || !current()) return null;
        if (!listEquals(bytes, readback)) {
          throw const FormatException('company_recovery_readback_mismatch');
        }
        await service.witnessSaved(
          db,
          company,
          readback,
          password,
          isCurrent: current,
        );
        await flushLocalDatabase();
        if (!current()) return null;
        if (!mounted) return null;
        final fingerprint = service.encryptedFingerprint(readback);
        await showDialog<void>(
          context: context,
          builder: (dialog) => AlertDialog(
            title: const Text('بصمة ملف استرداد الشركة'),
            content: SelectableText(
              'احتفظ بهذه البصمة ومعرّف الشركة خارج ملف النسخة وقاعدة البيانات. '
              'ليست البصمة كلمة المرور، ولا يجعل حفظها النسخة كاملة.\n\n'
              'معرّف الشركة: $company\nSHA-256: $fingerprint',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog),
                child: const Text('تم'),
              ),
            ],
          ),
        );
        return 0;
      }
      final bytes = await choose();
      if (bytes == null || !current()) return null;
      final confirmed = await _typedConfirmation(
        title: 'استرداد سجلات $label؟',
        description: 'ستُعاد السجلات المفقودة فقط من الملف الموثّق. لا تُستبدل السجلات القائمة، وتلزم مراجعة الاستعادة بعد أي كتابة.',
        word: 'RECOVER',
        action: 'استرداد السجلات',
      );
      if (confirmed != true || !current()) return null;
      try {
        final count = await service.recover(
          db,
          company,
          bytes,
          password,
          isCurrent: current,
        );
        if (count > 0) await flushLocalDatabase();
        return count;
      } on StateError catch (error) {
        if (mounted &&
            const {
              'company_backup_company_mismatch',
              'company_backup_device_mismatch',
            }.contains(error.message)) {
          _message('الملف يخص شركة أو جهازًا آخر. لم تتغير البيانات.');
          return null;
        }
        rethrow;
      }
    });
    if (result == null || !mounted) return;
    if (recover && result > 0) _refreshAfterMaintenance();
    _message(
      !recover
          ? 'حُفظ ملف الاسترداد وتحقق التطبيق من قراءته.'
          : result == 0
          ? 'لا توجد سجلات مفقودة ضمن هذا الملف.'
          : 'استُرد $result سجلًا. راجع الاستعادة قبل استئناف المزامنة.',
    );
  }
}
