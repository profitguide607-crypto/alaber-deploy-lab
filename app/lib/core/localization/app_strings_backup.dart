import 'app_strings.dart';

/// Display-only strings split out of app_strings.dart so both files stay below
/// the 500-line source limit enforced by scripts/check-line-limits.py.
/// No behaviour change: the restore guards themselves are untouched.
extension AppStringsBackupText on AppStrings {
  String _pick(String ar, String en) => isArabic ? ar : en;

  // R92 — in-field hints for warehouse flows (no external instructions)
  String get stockQuantityHint => _pick('مثال: 100', 'e.g. 100');
  String get issueQuantityHint => _pick('مثال: 5', 'e.g. 5');
  String get countedQuantityHint => _pick('مثال: 98', 'e.g. 98');
  String get stockReferenceHint => _pick('أمر الشراء', 'Purchase order');
  String get stockReasonHint => _pick('مثال: تلف', 'e.g. damage');
  String get unitCostHint => _pick('مثال: 10', 'e.g. 10');
  String get stockVariantSearchHint => _pick('اسم الصنف', 'Item name');
  String get warehouseNameHint => _pick('اسم المستودع', 'Warehouse name');
  String get amountHint => _pick('مثال: 100', 'e.g. 100');


  // Backup / restore guard states. Display only: the guards themselves are unchanged.
  String get backupNeedsMaintenance => _pick(
    'هناك مراجعة استعادة معلّقة — أكملها أولًا',
    'A restore review is pending — finish it first',
  );
  String get backupNeedsServerReview => _pick(
    'النسخة مرتبطة بالسيرفر — تحتاج مراجعة قبل الاستعادة',
    'This backup is tied to the server — it needs review before restore',
  );
  String get backupWrongDevice => _pick(
    'الملف مُصدَّر من جهاز آخر',
    'This file was exported from another device',
  );
  String get backupWrongCompany => _pick(
    'الملف يخصّ شركة أخرى',
    'This file belongs to another company',
  );
  String get backupInvalidFile => _pick(
    'الملف تالف أو ليس نسخة ألابِر',
    'The file is corrupted or is not an AlABER backup',
  );
  String get backupRestoreFailed => _pick(
    'تعذّر الاستعادة. تحقق من الملف وكلمة المرور',
    'Restore failed. Check the file and the password',
  );

  /// Maps a guard error code (message text) to a display string. Display only.
  String backupGuardText(String? code) {
    final c = (code ?? '').toLowerCase();
    if (c.contains('maintenance_required')) return backupNeedsMaintenance;
    if (c.contains('sync_requires_review')) return backupNeedsServerReview;
    if (c.contains('device_mismatch')) return backupWrongDevice;
    if (c.contains('company_mismatch')) return backupWrongCompany;
    if (c.contains('archive_size') ||
        c.contains('format') ||
        c.contains('corrupt') ||
        c.contains('invalid')) {
      return backupInvalidFile;
    }
    return backupRestoreFailed;
  }
  String get matched => _pick('مطابق', 'Matched');

  String get unmatched => _pick('غير مطابق', 'Unmatched');

  String get saveError => _pick('تعذر حفظ التغيير محلياً', 'Could not save the local change');

  String get reconciled =>
      _pick('الكشف مطابق مع القيود', 'Statement reconciled with ledger');

  String get cannotDisableLastManager => _pick('لا يمكن إزالة آخر مدير للشركة', 'The last company manager cannot be removed');

  String get loadUsersError => _pick('تعذر تحميل مستخدمي الشركة', 'Could not load company users');

  String get cannotDisableSelf => _pick('لا يمكنك تعطيل حسابك', 'You cannot disable your own account');

  String get cannotDisableLastLocalAdmin => _pick('لا يمكن تعطيل آخر مدير محلي', 'The last local admin cannot be disabled');

  String get passwordTooShort => _pick('كلمة المرور يجب أن تكون 8 أحرف على الأقل', 'Password must be at least 8 characters');

  String get emailAlreadyExists => _pick('البريد مستخدم محلياً بالفعل', 'This email is already used locally');

  String get invalidEmail => _pick('أدخل بريداً إلكترونياً صالحاً', 'Enter a valid email address');

  String get nameRequired => _pick('الاسم مطلوب', 'Name is required');

  String get disableAccountHelp => _pick('يمنع المستخدم من الدخول محلياً على هذا الجهاز.', 'Prevents this user from signing in locally on this device.');

  String get newPasswordOptional => _pick('كلمة مرور جديدة (اختياري)', 'New password (optional)');

  String get disableAccount => _pick('تعطيل الحساب', 'Disable account');

  String get enableAccountHelp => _pick('يسمح للمستخدم بالدخول محلياً على هذا الجهاز.', 'Allows this user to sign in locally on this device.');

  String get disabled => _pick('معطل', 'Disabled');

  String get enableAccount => _pick('تفعيل الحساب', 'Enable account');

  String get savedLocally => _pick('تم الحفظ محلياً', 'Saved locally');

  String get allowedPermissions => _pick('الصلاحيات المسموحة ضمن الشركة', 'Allowed permissions in this company');
}
