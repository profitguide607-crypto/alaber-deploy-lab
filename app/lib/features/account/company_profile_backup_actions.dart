part of 'local_data_management_screen.dart';

extension _CompanyProfileBackupActions on _LocalDataManagementScreenState {
  Future<void> _companyProfileFile(
    LocalDatabase db,
    String companyId, {
    required bool restore,
  }) async {
    final saved = await _maintenance<bool>(db, () async {
      const backup = CompanyProfileBackup();
      final actor = ref.read(sessionProvider).asData?.value;
      final owner = _requireOwner(db);
      final company = LocalEntityStore(db).get('company', companyId);
      bool current() =>
          mounted &&
          identical(db, ref.read(localDatabaseProvider).asData?.value) &&
          identical(actor, ref.read(sessionProvider).asData?.value) &&
          ref.read(selectedCompanyProvider) == companyId &&
          _requireOwner(db).id == owner.id;
      if (!current() || company?['local_only'] != true) return false;
      if (!restore) {
        final password = await _companyProfilePassword();
        if (password == null || !current()) return false;
        db.deviceId();
        final bytes = await backup.export(db, companyId, password);
        if (!current()) return false;
        return _saveSnapshotFile(
          bytes,
          'company-profile-${DateTime.now().millisecondsSinceEpoch}.alaberprofile',
          extension: 'alaberprofile',
        );
      }
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(
            label: 'Encrypted company profile',
            extensions: ['alaberprofile'],
          ),
        ],
      );
      if (file == null || !current()) return false;
      if (await file.length() > CompanyProfileBackup.maxFileBytes) {
        throw const FormatException('company_profile_backup_too_large');
      }
      final bytes = await file.readAsBytes();
      if (!current()) return false;
      final password = await _companyProfilePassword(
        company: '${company?['name_ar'] ?? companyId}',
      );
      if (password == null || !current()) return false;
      try {
        await backup.restore(
          db,
          companyId,
          bytes,
          password,
          isCurrent: current,
        );
      } on StateError catch (error) {
        if (error.message == 'company_profile_backup_company_mismatch' ||
            error.message == 'company_profile_backup_device_mismatch') {
          if (mounted) {
            _message('الملف يخص شركة أو جهازًا آخر. لم تتغير البيانات.');
          }
          return false;
        }
        rethrow;
      }
      await flushLocalDatabase();
      return true;
    });
    if (saved != true || !mounted) return;
    if (restore) ref.invalidate(companyProfileProvider(companyId));
    _message(
      restore
          ? 'استُعيدت بيانات تعريف الشركة فقط.'
          : 'صُدّر ملف تعريف الشركة المشفّر فقط.',
    );
  }

  Future<String?> _companyProfilePassword({String? company}) {
    var password = '';
    return showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(
          company == null ? 'تشفير ملف تعريف الشركة' : 'استعادة تعريف $company',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              company == null
                  ? 'احفظ كلمة مرور من 12 حرفًا على الأقل. الاستعادة لهذه الشركة وعلى هذا الجهاز فقط.'
                  : 'سيُستبدل الاسم والعنوان والمدينة ورمز الدولة فقط. لن تتغير المعاملات.',
            ),
            TextField(
              obscureText: true,
              onChanged: (value) => password = value,
              decoration: const InputDecoration(labelText: 'كلمة مرور الملف'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              if (password.length >= 12 && password.length <= 256) {
                Navigator.pop(dialog, password);
              } else {
                showAutoSnack(context, 'استخدم من 12 إلى 256 حرفًا.');
              }
            },
            child: Text(company == null ? 'تصدير' : 'استعادة'),
          ),
        ],
      ),
    );
  }
}
