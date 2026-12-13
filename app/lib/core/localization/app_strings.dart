import 'package:flutter/widgets.dart';
import '../authorization/native_imported_role.dart';
export 'app_strings_backup.dart';

part 'marketplace_strings.dart';
part 'permission_strings.dart';
part 'settings_labels_strings.dart';

class AppStrings {
  const AppStrings(this.locale);
  final Locale locale;
  bool get isArabic => locale.languageCode == 'ar';
  TextDirection get direction =>
      isArabic ? TextDirection.rtl : TextDirection.ltr;
  String get languageName => isArabic ? 'العربية' : 'English';

  String get catalogFilterCompany => _t('الشركة', 'Company');
  String get catalogFilterWarehouse => _t('المستودع', 'Warehouse');
  String get catalogFilterAllCompanies => _t('كل الشركات', 'All companies');
  String get catalogFilterAllWarehouses =>
      _t('كل المستودعات والمسودات', 'All warehouses and drafts');
  String get catalogFilterEmpty =>
      _t('لا منتجات بهذا الفلتر', 'No products match these filters');

  String get previousProduct => _t('السابق', 'Previous product');
  String get nextProduct => _t('التالي', 'Next product');
  String get newProduct => _t('منتج جديد', 'New product');
  String editProduct(String name) => _t('تعديل $name', 'Edit $name');
  String get productName => _t('اسم المنتج', 'Product name');
  String get itemCodeSku => _t('رمز الصنف SKU', 'Item code (SKU)');
  String get brand => _t('العلامة التجارية', 'Brand');
  String get attributesAndDimensions => _t('الخصائص والأبعاد', 'Attributes & dimensions');
  String get attributesHint => _t('الاسم=القيمة · سطر لكل خاصية', 'name=value · one property per line');
  String get descriptionLabel => _t('الوصف', 'Description');
  String get salePrice => _t('سعر البيع', 'Sale price');
  String get costPrice => _t('سعر التكلفة', 'Cost price');
  String get currency => _t('العملة', 'Currency');
  String get discountPercent => _t('خصم %', 'Discount %');
  String get warehouseQuantity => _t('الكمية في المستودع', 'Warehouse quantity');
  String get stockAdjustmentReason => _t('سبب تسوية الجرد (اختياري)', 'Stock adjustment reason (optional)');
  String get stockCountNote => _t('ملاحظة توضيحية للعد الفعلي إن وجدت', 'Optional note for the physical count');
  String get stockValuationNotice => _t('خفض الكمية يُقيّم بتكلفة المخزون المرجحة، لا بسعر البطاقة. الزيادة تستخدم التكلفة المدخلة وحساب جرد مصرحاً؛ لا مستحق مورد تلقائي ولا استيراد افتتاح قديم.', 'Decreases use weighted inventory cost, not the card price. Increases use the entered cost and an authorized inventory account; no automatic supplier payable or legacy opening import is created.');
  String marginSummary(String margin, String net) => _t('هامش $margin · صافي $net', 'Margin $margin · net $net');
  String get addImages => _t('إضافة صور', 'Add images');
  String get productVideoUrl => _t('رابط فيديو المنتج', 'Product video URL');
  String progressPercent(int percent) => _t('اكتمال $percent%', '$percent% complete');
  String get close => _t('إغلاق', 'Close');

  String get home => _t('الرئيسية', 'Home');
  String get categories => _t('التصنيفات', 'Categories');
  String get orders => _t('طلباتي', 'My orders');
  String get account => _t('حسابي', 'Account');
  String get signIn => _t('تسجيل الدخول', 'Sign in');
  String get signOut => _t('تسجيل الخروج', 'Sign out');
  String get sessionManagement => _t('إدارة الجلسات', 'Session management');
  String get currentSession => _t('هذه الجلسة', 'This session');
  String get otherSession => _t('جلسة أخرى', 'Other session');
  String get sessionStarted => _t('بدأت', 'Started');
  String get sessionExpires => _t('تنتهي', 'Expires');
  String get revokeSession => _t('إنهاء الجلسة', 'Sign out session');
  String get confirmRevokeSession => _t('هل تريد إنهاء هذه الجلسة؟', 'Sign out this session?');
  String get sessionRevoked => _t('تم إنهاء الجلسة', 'Session signed out');
  String get noActiveSessions => _t('لا توجد جلسات نشطة', 'No active sessions');
  String get email => _t('البريد الإلكتروني', 'Email');
  String get password => _t('كلمة المرور', 'Password');
  String get changePassword => _t('تغيير كلمة المرور', 'Change password');
  String get changePasswordRequired => _t(
    'يجب تغيير كلمة المرور الافتراضية قبل متابعة استخدام التطبيق.',
    'You must change the default password before continuing.',
  );
  String get newPassword => _t('كلمة المرور الجديدة', 'New password');
  String get confirmPassword => _t('تأكيد كلمة المرور', 'Confirm password');
  String get savePassword => _t('حفظ كلمة المرور', 'Save password');
  String get passwordMismatch => _t(
    'كلمتا المرور غير متطابقتين',
    'Passwords do not match',
  );
  String get passwordRequirements => _t(
    'يجب أن تتكون كلمة المرور من 12 محرفاً على الأقل.',
    'Password must be at least 12 characters.',
  );
  String get localPasswordNotice => _t(
    'تُحفظ كلمة المرور محلياً بشكل آمن، ولا يتطلب تغييرها اتصالاً بالإنترنت.',
    'The password is stored securely on this device; changing it does not require internet.',
  );
  String get retry => _t('إعادة المحاولة', 'Retry');
  String get empty => _t('لا توجد بيانات للعرض حالياً', 'Nothing to show yet');
  String get networkError => _t(
    'تعذر الاتصال بالخدمة. تحقق من الشبكة وحاول مجدداً.',
    'Could not connect. Check your network and retry.',
  );
  String get syncNow => _t('مزامنة الآن', 'Sync now');
  String get syncUpToDate => _t('المزامنة محدثة', 'Sync is up to date');
  String get syncPending => _t('عمليات بانتظار المزامنة', 'Operations pending sync');
  String get syncFailed => _t('تعذرت المزامنة', 'Sync failed');
  String get welcome =>
      _t('جمالك يبدأ من اختيارك', 'Beauty begins with your choice');
  String get subtitle => _t(
    'منتجات مختارة بعناية، وتجربة شراء أسهل.',
    'Thoughtfully selected products, an easier way to shop.',
  );
  String get featured => _t('منتجات مميزة', 'Featured products');
  String get productOptions => _t('خيارات المنتج', 'Product options');
  String get previous => _t('السابق', 'Previous');
  String get next => _t('التالي', 'Next');
  String get adminCatalog => _t('إدارة الكتالوج', 'Catalog management');
  String get screenPermissions => _t('الشاشات', 'Screens');
  String get servicePermissions => _t('الخدمات والعمليات', 'Services & operations');
  String get marketplaceExplorer =>
      _t('مستكشف السوق والمصادر', 'Marketplace explorer');
  String get marketplaceSubtitle =>
      _t('سوق متعدد المصادر', 'Multi-source marketplace');
  String get marketplaceFactsNotice => _t(
    'تظهر الحقائق الموثقة من المصدر فقط. القيم غير المعروفة لا تتحول إلى افتراضات، وMOQ والصلاحية والتنفيذ تخضع لقدرات كل مصدر.',
    'Only source-backed facts are shown. Unknown values are never inferred; MOQ, expiry, and fulfillment depend on each source capability.',
  );
  String get marketplaceListingType => _t('نوع العرض', 'Listing type');
  String get marketplaceFulfillment => _t('مسار التنفيذ', 'Fulfillment');
  String get marketplaceMinMoq => _t('MOQ الأدنى', 'Minimum MOQ');
  String get marketplaceMaxMoq => _t('MOQ الأعلى', 'Maximum MOQ');
  String get marketplaceMoq => _t('الحد الأدنى', 'MOQ');
  String get marketplaceExpiryAvailable =>
      _t('تتبع دفعات متاح', 'Lot tracking available');
  String get marketplaceSelectCompany => _t(
    'اختر شركة لفتح مستكشف السوق',
    'Select a company to open the marketplace explorer',
  );
  String get marketplaceLoadError =>
      _t('تعذر تحميل القوائم من السيرفر', 'Could not load source listings');
  String get marketplaceEmpty => _t(
    'لا توجد قوائم تطابق الفلاتر الحالية',
    'No listings match the current filters',
  );
  String get marketplaceUnlinked =>
      _t('قائمة غير مربوطة بمنتج داخلي', 'Unlinked source listing');
  String get marketplaceDirectSource => _t('مصدر مباشر', 'Direct source');
  String get unknown => _t('غير موثق', 'Unknown');
  String get all => _t('الكل', 'All');
  String get createCategory => _t('إنشاء فئة', 'Create category');
  String get createProduct => _t('إنشاء منتج', 'Create product');
  String get catalogDrafts => _t('مسودات الكتالوج', 'Catalog drafts');
  String get bundleRecipes => _t('وصفات المنتجات المركبة', 'Bundle recipes');
  String get missingRecipe => _t('وصفة ناقصة', 'Recipe missing');
  String get noDrafts =>
      _t('لا توجد مسودات لهذا السياق', 'No drafts for this scope');
  String get noRecipes => _t('لا توجد وصفات مسجلة', 'No recipes recorded');
  String get productImages => _t('صور المنتج', 'Product images');
  String get addImage => _t('إضافة صورة', 'Add image');
  String get imageUrl => _t('رابط الصورة HTTPS', 'HTTPS image URL');
  String get altText => _t('النص البديل', 'Alt text');
  String get primaryImage => _t('الصورة الأساسية', 'Primary image');
  String get removeImage => _t('حذف الصورة', 'Remove image');
  String get imageRegistered =>
      _t('تم تسجيل الصورة من السيرفر', 'Image registered by the server');
  String get imageStoragePending => _t(
    'رفع الملف الفعلي يحتاج مخزن ملفات معتمداً؛ هذا النموذج يسجل رابطاً HTTPS فقط.',
    'Binary upload needs an approved file store; this form registers an HTTPS URL only.',
  );
  String get slug => _t('المعرّف الداخلي للصنف', 'Internal item identifier');
  String get slugHelper => _t(
    'رمز فريد يُستخدم داخلياً ولا يظهر للعميل.',
    'A unique internal code that is not shown to customers.',
  );
  String get nameArabic => _t('الاسم بالعربية', 'Arabic name');
  String get nameEnglish => _t('الاسم بالإنجليزية', 'English name');
  String get description => _t('الوصف', 'Description');
  String get sku => _t('رمز الصنف (SKU)', 'Item code (SKU)');
  String get variantName => _t('الوصف أو العبوة', 'Description or package');
  String get unitPrice => _t('سعر البيع', 'Sale price');
  String get companyCurrency => _t('عملة الشركة', 'Company currency');
  String get functionalCurrencyRequired => _t(
    'اضبط العملة الوظيفية للشركة من شاشة العملات قبل حفظ السعر.',
    'Set the company functional currency in Currency settings before saving a price.',
  );
  String get profileSelectCompany => _t(
    'اختر الشركة لعرض ملفها',
    'Select a company to view its profile.',
  );
  String get companyCurrencyNotSet => _t('العملة غير محددة', 'Currency not set');
  String get locallySavedOnDevice =>
      _t('محفوظ محلياً على هذا الجهاز', 'Saved locally on this device');
  String get category => _t('الفئة', 'Category');
  String get publish => _t('نشر المنتج', 'Publish product');
  String get draftSaved => _t(
    'حُفظ المنتج كمسودة من السيرفر',
    'Product saved as a server-side draft',
  );
  String get catalogWriteRequired => _t(
    'لا يتيح حسابك إدارة الكتالوج. الصلاحيات تُحسم على السيرفر.',
    'This account cannot manage the catalog. The server remains authoritative for permissions.',
  );
  String get selectCategory =>
      _t('أنشئ أو اختر فئة أولاً', 'Create or select a category first');
  String get invalidAmount => _t(
    'أدخل مبلغاً صالحاً بدقة العملة الوظيفية',
    'Enter a valid amount using the functional currency precision',
  );
  String get invalidField =>
      _t('تحقق من البيانات المدخلة', 'Check the entered value');
  String get permissionDenied => _t(
    'لا تملك صلاحية تنفيذ هذه العملية',
    'You are not authorized to perform this operation',
  );
  String get operationConflict => _t(
    'لم يستوفِ السجل شروط العملية. راجع المتطلبات على السيرفر.',
    'The record does not meet the operation requirements. Review server validation.',
  );
  String get publishRequirements => _t(
    'يظل المنتج مسودة حتى يوافق السيرفر على شروط النشر والأسعار الفعالة لكل شركة.',
    'The product remains a draft until the server accepts publication rules and effective pricing for every company.',
  );
  String get adminInventory =>
      _t('المستودعات والمخزون', 'Warehouses & inventory');
  String get noWarehouses => _t(
    'لا يوجد مستودع لهذه الشركة بعد. أنشئ المستودع الرئيسي من إدارة المستودعات.',
    'This company has no warehouse yet. Create its main warehouse in warehouse management.',
  );
  String get manageWarehouses => _t('إدارة المستودعات', 'Manage warehouses');
  String get financialReports => _t('التقارير المالية', 'Financial reports');
  String get reportType => _t('نوع التقرير', 'Report type');
  String get trialBalance => _t('ميزان المراجعة', 'Trial balance');
  String get profitLoss => _t('الأرباح والخسائر', 'Profit and loss');
  String get balanceSheet => _t('الميزانية العمومية', 'Balance sheet');
  String get fromDate => _t('من تاريخ', 'From date');
  String get toDate => _t('إلى تاريخ', 'To date');
  String get asOfDate => _t('كما في', 'As of');
  String get reportCurrency => _t('عملة العرض', 'Report currency');
  String get reportCompanies => _t('الشركات المشمولة', 'Included companies');
  String get noReportCompanies =>
      _t('لا توجد شركات متاحة للتقرير', 'No companies available for reporting');
  String get functionalCurrency => _t('العملة الوظيفية', 'Functional currency');
  String get costCenter => _t('مركز التكلفة', 'Cost center');
  String get costCenterAdmin =>
      _t('إدارة مراكز التكلفة', 'Cost center administration');
  String get createCostCenter => _t('إنشاء مركز تكلفة', 'Create cost center');
  String get noCostCenters => _t('لا توجد مراكز تكلفة', 'No cost centers');
  String get parentCostCenter =>
      _t('المركز الأب (اختياري)', 'Parent center (optional)');
  String get noParent => _t('بلا مركز أب', 'No parent');
  String get costCenterType => _t('نوع المركز', 'Center type');
  String get centerCode => _t('رمز المركز', 'Center code');
  String get warehouseCount => _t('عدد المستودعات', 'Warehouses');
  String get assignWarehouse => _t('ربط مستودع', 'Assign warehouse');
  String get onlyBranchCenters => _t(
    'يسمح بإسناد المستودعات إلى مراكز الفروع فقط؛ يفرض السيرفر ذلك.',
    'Warehouses can only be assigned to branch centers; the server enforces this.',
  );
  String get assign => _t('إسناد', 'Assign');
  String get unassign => _t('فك الربط', 'Unassign');
  String get centerAccess => _t(
    'نطاق الوصول للمركز والشجرة التابعة',
    'Center and descendant access scope',
  );
  String get grantAccess => _t('منح وصول', 'Grant access');
  String get revokeAccess => _t('سحب وصول', 'Revoke access');
  String get userId => _t('معرف المستخدم ضمن الشركة', 'Company user ID');
  String get userIdServerValidates => _t(
    'أدخل معرف مستخدم الشركة؛ يتحقق السيرفر من عضويته ويسجل التغيير بالتدقيق.',
    'Enter a company user ID; the server validates membership and audits the change.',
  );
  String get branch => _t('فرع', 'Branch');
  String get department => _t('قسم', 'Department');
  String get project => _t('مشروع', 'Project');
  String get other => _t('أخرى', 'Other');
  String get centerActionRejected => _t(
    'رفض السيرفر العملية: تحقق من الشركة والمركز والمستخدم أو نوع المركز.',
    'The server rejected the action; check company, center, user, and center type.',
  );
  String get centerActionSaved =>
      _t('تم حفظ تغيير مركز التكلفة', 'Cost center change saved');
  String get invalidValue =>
      _t('تحقق من القيمة المدخلة', 'Check the entered value');
  String get allCostCenters =>
      _t('كل المراكز ضمن النطاق', 'All centers in scope');
  String get costCenterUnavailable => _t(
    'تعذر تحميل المراكز؛ يظل نطاق الصلاحية مفروضاً على السيرفر.',
    'Centers could not be loaded; the server still enforces access scope.',
  );
  String get runReport => _t('عرض التقرير', 'Run report');
  String get reportLoadError => _t(
    'تعذر تحميل التقرير. تحقق من الصلاحية والتاريخ وأسعار الصرف.',
    'Could not load the report. Check access, dates, and exchange rates.',
  );
  String get reportDateOrder => _t(
    'يجب ألا يسبق تاريخ البداية تاريخ النهاية',
    'Start date must not be after end date',
  );
  String get reportTranslationWarning => _t(
    'تُعرض المبالغ بعملة التقرير. تحويل العملات يعتمد سعر الصرف التاريخي؛ يلزم توفر السعر لإكمال التقرير.',
    'Amounts use the report currency. Currency conversion requires the applicable historical exchange rate.',
  );
  String get exchangeRates =>
      _t('أسعار الصرف المطبقة', 'Applied exchange rates');
  String get translationBasis =>
      _t('أساس توقيت الترجمة', 'Translation timing basis');
  String get transactionTimestamp =>
      _t('سعر تاريخ الحركة', 'Transaction-date rate');
  String get periodEndRate => _t('سعر نهاية الفترة', 'Period-end rate');
  String get debit => _t('مدين', 'Debit');
  String get credit => _t('دائن', 'Credit');
  String get revenue => _t('الإيرادات', 'Revenue');
  String get expenses => _t('المصروفات', 'Expenses');
  String get netIncome => _t('صافي الدخل', 'Net income');
  String get assets => _t('الأصول', 'Assets');
  String get liabilities => _t('الالتزامات', 'Liabilities');
  String get equity => _t('حقوق الملكية', 'Equity');
  String get translationAdjustment =>
      _t('تسوية ترجمة العملة', 'Currency translation adjustment');
  String get liabilitiesAndEquity =>
      _t('الالتزامات وحقوق الملكية', 'Liabilities and equity');
  String get balanced => _t('متوازن', 'Balanced');
  String get yes => _t('نعم', 'Yes');
  String get no => _t('لا', 'No');
  String get createWarehouse => _t('إنشاء مستودع', 'Create warehouse');
  String get selectWarehouse => _t('اختر المستودع', 'Select warehouse');
  String get warehouseCode => _t(
    'رمز المستودع (أحرف لاتينية كبيرة)',
    'Warehouse code (uppercase Latin)',
  );
  String get storefrontEnabled => _t('إتاحته في المتجر', 'Enable storefront');
  String get inventoryValuation =>
      _t('تقييم المخزون من السيرفر', 'Server inventory valuation');
  String get stockedVariants => _t('أصناف مخزّنة', 'Stocked variants');
  String get inventoryUnits => _t('الوحدات', 'Units');
  String get inventoryValue => _t('القيمة', 'Value');
  String get noInventory =>
      _t('لا توجد أرصدة موجبة حالياً', 'No positive inventory balances');
  String get inventoryPermissionNotice => _t(
    'عرض المستودعات يتطلب صلاحية المخزون؛ يسمح السيرفر أو يمنع كل شركة على حدة.',
    'Warehouse access requires inventory permission; the server authorizes each company separately.',
  );
  String get valuationPermissionNotice => _t(
    'عرض التقييم المالي يتطلب reports:read في الشركة المحددة.',
    'Valuation requires reports:read for the selected company.',
  );
  String get warehouseCreated => _t('تم إنشاء المستودع', 'Warehouse created');
  String get active => _t('نشط', 'Active');
  String get inactive => _t('معطل', 'Inactive');
  String get hidden => _t('مخفي', 'Hidden');
  String get receiveStock => _t('استلام مخزون', 'Receive stock');
  String get adjustStock => _t('تسوية مخزون', 'Adjust stock');
  String get stockVariant => _t('الصنف المخزني', 'Stock item');
  String get searchStockVariant =>
      _t('ابحث بالاسم أو الرمز', 'Search by name or SKU');
  String get stockReference =>
      _t('مرجع المستند/الجرد', 'Document or count reference');
  String get stockUnitCost => _t('تكلفة الوحدة', 'Unit cost');
  String get stockReceiptType => _t('نوع الاستلام', 'Receipt type');
  String get addStockLine =>
      _t('إضافة الصنف إلى المستند', 'Add item to receipt');
  String get receiptLines => _t('أصناف مستند الاستلام', 'Receipt items');
  String get openingStock => _t('رصيد افتتاحي', 'Opening stock');
  String get purchaseReceipt => _t('استلام مشتريات', 'Purchase receipt');
  String get increaseStock => _t('زيادة', 'Increase');
  String get decreaseStock => _t('نقص', 'Decrease');
  String get movementHistory => _t('حركات المخزون', 'Inventory movements');
  String get inventoryAudit => _t('سجل التدقيق', 'Audit trail');
  String get movementTime => _t('التاريخ', 'Date');
  String get movementActor => _t('المنفذ', 'Actor');
  String get journalNumber => _t('رقم القيد', 'Journal entry');
  String get movementIn => _t('استلام/زيادة', 'Receipt/increase');
  String get movementOut => _t('صرف/نقص', 'Issue/decrease');
  String get movementType => _t('نوع الحركة', 'Movement type');
  String get decreaseCostNote => _t(
    'ستستخدم التسوية متوسط التكلفة المحسوب على السيرفر، مع منع صرف الرصيد المحجوز أو تجاوز المتاح.',
    'The server uses weighted average cost and prevents issuing reserved or unavailable stock.',
  );
  String get auditInventoryReceived => _t('استلام مخزون', 'Inventory received');
  String get auditInventoryAdjusted => _t('تسوية مخزون', 'Inventory adjusted');
  String get auditWarehouseCreated => _t('إنشاء مستودع', 'Warehouse created');
  String get movementOpening => _t('رصيد افتتاحي', 'Opening balance');
  String get movementReceipt => _t('استلام', 'Receipt');
  String get movementAdjustment => _t('تسوية', 'Adjustment');
  String get movementSale => _t('بيع', 'Sale');
  String get movementReturn => _t('مرتجع بيع', 'Sales return');
  String get movementTransfer => _t('تحويل مستودع', 'Warehouse transfer');
  String get confirmStockMovement => _t(
    'تأكيد ترحيل حركة المخزون؟ سيُنشأ قيد محاسبي غير قابل للتعديل.',
    'Post this inventory movement? It creates an immutable accounting entry.',
  );
  String get stockMovementSaved => _t(
    'تم ترحيل الحركة وتحديث سجل التدقيق',
    'Movement posted and audit trail updated',
  );
  String get switchLanguage => _t('English', 'العربية');
  String get invalidCredentials => _t(
    'تعذر تسجيل الدخول. تحقق من البيانات وحاول مجدداً.',
    'Sign in failed. Check your details and try again.',
  );
  String get rememberMe =>
      _t('تذكرني على هذا الجهاز', 'Remember me on this device');
  String get createAccount => _t('إنشاء حساب', 'Create account');
  String get name => _t('الاسم', 'Name');
  String get phone => _t('رقم الهاتف (اختياري)', 'Phone (optional)');
  String get noProducts => _t('لا توجد منتجات مطابقة', 'No matching products');
  String get remove => _t('إزالة', 'Remove');
  String get addAddress => _t('إضافة عنوان', 'Add address');
  String get deliveryAddress => _t('عنوان التوصيل', 'Delivery address');
  String get placeOrder => _t('تأكيد الطلب', 'Place order');
  String get orderPlaced =>
      _t('تم إرسال الطلب إلى السيرفر', 'Order submitted to the server');
  String get order => _t('الطلب', 'Order');
  String orderAction(String status) => switch (status) {
    'confirmed' => _t('تأكيد الطلب', 'Confirm order'),
    'processing' => _t('بدء التجهيز', 'Start processing'),
    'shipped' => _t('تسجيل الشحن', 'Mark shipped'),
    'delivered' => _t('تسجيل التسليم', 'Mark delivered'),
    'cancelled' => _t('إلغاء الطلب', 'Cancel order'),
    _ => status,
  };
  String get shipment => _t('الشحنة', 'Shipment');
  String shipmentStatus(String status) => switch (status) {
    'in_transit' => _t('قيد النقل', 'In transit'),
    'delivery_failed' => _t('تعذر التسليم', 'Delivery failed'),
    'delivered' => _t('تم التسليم', 'Delivered'),
    _ => status,
  };
  String shipmentAction(String status) => switch (status) {
    'delivery_failed' => _t('تسجيل تعذر التسليم', 'Mark delivery failed'),
    'in_transit' => _t('إعادة الشحنة إلى قيد النقل', 'Mark back in transit'),
    _ => status,
  };
  String get quantity => _t('الكمية', 'Quantity');
  String get available => _t('المتاح', 'Available');
  String get increaseQuantity => _t('زيادة الكمية', 'Increase quantity');
  String get decreaseQuantity => _t('تقليل الكمية', 'Decrease quantity');
  String get cartContextMismatch => _t(
    'عناصر السلة لا تتبع الشركة والمستودع نفسيهما؛ حدّث السلة قبل المتابعة.',
    'Cart items do not share the same company and warehouse. Refresh the cart before continuing.',
  );
  String get invoice => _t('الفاتورة', 'Invoice');
  String get downloadInvoicePdf => _t('تنزيل PDF', 'Download PDF');
  String get downloadThermalFile => _t('تنزيل ESC/POS', 'Download ESC/POS');
  String get thermalFileHelp => _t(
    'ملف للتنزيل فقط؛ يتطلب برنامجاً أو طابعة خارجية، ولا يرسل التطبيق أمراً للطابعة مباشرة.',
    'Download only; an external printer or software is required. The app does not print directly.',
  );
  String get invoiceFileSaved => _t('تم حفظ ملف الفاتورة', 'Invoice file saved');
  String get fileSaveCancelled => _t('أُلغي حفظ الملف', 'File save cancelled');
  String reconciliationDifferences(int count) => _t(
    'توجد $count فروقات تحتاج تسوية',
    '$count reconciliation differences require review',
  );


  String _t(String ar, String en) => isArabic ? ar : en;
}

extension AppStringsContext on BuildContext {
  AppStrings get strings => AppStrings(Localizations.localeOf(this));
}
