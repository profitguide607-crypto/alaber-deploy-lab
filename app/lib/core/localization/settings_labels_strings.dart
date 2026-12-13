part of 'app_strings.dart';

extension SettingsLabelsStrings on AppStrings {
  String get fileSaveError => _t('تعذر تنزيل ملف الفاتورة', 'Could not download invoice file');
  String get recipient => _t('المستلم', 'Recipient');
  String get city => _t('المدينة', 'City');
  String get addressLine => _t('العنوان التفصيلي', 'Address line');
  String get countryCode =>
      _t('رمز الدولة (حرفان)', 'Country code (2 letters)');
  String get cancel => _t('إلغاء', 'Cancel');
  String get save => _t('حفظ', 'Save');
  String get purchasing => _t('المشتريات والموردون', 'Purchasing & suppliers');
  String get purchaseOrders => _t('أوامر الشراء', 'Purchase orders');
  String get supplierStatement => _t('كشف حساب المورد', 'Supplier statement');
  String get selectSupplier => _t('اختر المورد', 'Choose supplier');
  String get noSuppliers => _t(
    'لا يوجد موردون ضمن نطاق الشركة',
    'No suppliers in this company scope',
  );
  String get openingBalance => _t('الرصيد الافتتاحي', 'Opening balance');
  String get currentBalance => _t('الرصيد الجاري', 'Current balance');
  String get ledgerBalance => _t('رصيد دفتر الأستاذ', 'Ledger balance');
  String get receipts => _t('الاستلامات', 'Receipts');
  String get returns => _t('المرتجعات', 'Returns');
  String get payments => _t('الدفعات', 'Payments');
  String get createPurchaseOrder =>
      _t('إنشاء أمر شراء', 'Create purchase order');
  String get supplier => _t('المورد', 'Supplier');
  String get variantId => _t('معرّف الصنف', 'Variant ID');
  String get unitCost => _t('تكلفة الوحدة', 'Unit cost');
  String get reference => _t('المرجع', 'Reference');
  String get warehouseId => _t('معرّف المستودع', 'Warehouse ID');
  String get paymentAccount => _t('حساب الدفع', 'Payment account');
  String get amount => _t('المبلغ', 'Amount');
  String get submitForApproval => _t('إرسال للاعتماد', 'Submit for approval');
  String get approve => _t('اعتماد', 'Approve');
  String get markOrdered => _t('تأكيد الطلب', 'Mark ordered');
  String get receive => _t('استلام', 'Receive');
  String get returnGoods => _t('مرتجع', 'Return');
  String get paySupplier => _t('دفع للمورد', 'Pay supplier');
  String get actionSucceeded => _t('تم تنفيذ العملية', 'Action completed');
  String get auditRecorded => _t('سُجلت العملية للتدقيق', 'Action recorded for audit');
  String get permissionsTitle => _t('الصلاحيات وإدارة المستخدمين', 'Permissions & user administration');
  String get permissionsSubtitle => _t('الصلاحيات ونطاق الشركة وإدارة المستخدمين', 'Permissions, company scope, and users');
  String get userManagementTitle => _t('المستخدمون ضمن الشركة', 'Users in this company');
  String get selectUser => _t('المستخدم', 'User');
  String get noCompanyScope => _t('لا توجد شركة ضمن نطاق هذه الجلسة', 'No company is in this session scope');
  String get noUsers => _t('لا يوجد مستخدمون ضمن هذه الشركة', 'No users are available in this company');
  String get companyIsolationNotice => _t('يعرض التطبيق نطاق شركة واحدة فقط؛ يفرض السيرفر عزل الصلاحيات.', 'Only one company scope is shown at a time; the server enforces isolation.');
  String get permissionScopeHelp => _t('تُحفظ التغييرات محلياً أولاً، ولا تمنح صلاحية خارج الشركة المحددة.', 'Changes are stored locally first and never grant access outside the selected company.');
  String get serverAuthoritative => _t('حساب سحابي: العرض من الذاكرة المحلية فقط، والسيرفر هو صاحب القرار النهائي.', 'Cloud account: this is a local read-only view; the server remains authoritative.');
  String get localPermissionsNotice => _t('حساب محلي: تُفرض الصلاحيات على هذا الجهاز ولا تنشئ تفويضاً سحابياً.', 'Local account: permissions are enforced on this device and create no cloud authorization.');
  String get syncEnabled => _t('المزامنة التلقائية مفعلة', 'Automatic sync is enabled');
  String get syncDisabled => _t('المزامنة التلقائية متوقفة', 'Automatic sync is disabled');
  String get signInRequired => _t('يلزم تسجيل الدخول', 'Sign in is required');
  String get granted => _t('ممنوح', 'Granted');
  String get denied => _t('مرفوض', 'Denied');
  String get grant => _t('منح', 'Grant');
  String get disable => _t('تعطيل', 'Disable');
  String get addUser => _t('إضافة مستخدم', 'Add user');
  String get editUser => _t('تعديل المستخدم', 'Edit user');
  String get saveLocally => _t('حفظ محلياً', 'Save locally');
}
