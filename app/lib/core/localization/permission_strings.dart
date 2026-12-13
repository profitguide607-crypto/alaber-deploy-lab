part of 'app_strings.dart';

extension AppStringsPermissions on AppStrings {
  String get cloudMembers =>
      _t('أعضاء الشركة من السيرفر', 'Company members from server');
  String get cloudMember => _t('عضو سحابي بالشركة', 'Cloud company member');
  String get localDeviceUser =>
      _t('مستخدم محلي على هذا الجهاز', 'Local user on this device');
  String get companyRoles => _t('أدوار الشركة', 'Company roles');
  String get effectiveCompanyPermissions => _t(
    'الصلاحيات الفعلية ضمن هذه الشركة',
    'Effective permissions in this company',
  );
  String get cloudUsersReadOnly => _t(
    'تُقرأ العضويات من السيرفر؛ تغيير العضوية والدور يتطلب اتصالاً، والصلاحيات الفعلية للقراءة فقط.',
    'Memberships are server-sourced; membership and role changes require a connection, and effective permissions are read-only.',
  );
  String get grantMembership => _t('منح عضوية', 'Grant membership');
  String get grantMembershipTitle => _t('منح عضوية بالشركة', 'Grant company membership');
  String get membershipEmailHelp => _t(
    'أدخل البريد فقط. يجب أن يكون الحساب مسجلاً ونشطاً؛ يُسند دور customer تلقائياً.',
    'Enter only the email address. The account must already be registered and active; the customer role is assigned automatically.',
  );
  String get addRole => _t('إضافة دور', 'Add role');
  String get removeRole => _t('إزالة الدور', 'Remove role');
  String get revokeMembership => _t('إلغاء العضوية', 'Revoke membership');
  String get confirmRevokeMembership => _t(
    'سيزول كل وصول وأدوار هذا المستخدم ضمن الشركة المختارة فقط. هل تريد المتابعة؟',
    'All access and roles for this user in the selected company will be removed. Continue?',
  );
  String get confirmRemoveRole => _t(
    'سيُزال هذا الدور من الشركة المختارة فقط. هل تريد المتابعة؟',
    'This role will be removed from the selected company only. Continue?',
  );
  String get membershipGranted => _t('تم منح العضوية من السيرفر', 'Membership granted by server');
  String get membershipRevoked => _t('تم إلغاء العضوية من السيرفر', 'Membership revoked by server');
  String get roleAssigned => _t('تم إسناد الدور من السيرفر', 'Role assigned by server');
  String get roleRemoved => _t('تمت إزالة الدور من السيرفر', 'Role removed by server');
  String get cloudMutationForbidden => _t(
    'لا تملك صلاحية إدارة أعضاء هذه الشركة أو أدوارهم.',
    'You cannot manage members or roles in this company.',
  );
  String get cloudMutationBadRequest => _t('تحقق من البريد والبيانات المدخلة.', 'Check the email and submitted values.');
  String get cloudMutationNotFound => _t('لم يُعثر على العضو أو الشركة المطلوبة.', 'The requested member or company was not found.');
  String get cloudMutationConflict => _t(
    'حُظر التغيير لحماية سلامة الوصول؛ قد يكون المستخدم آخر مدير نشط.',
    'The change was blocked to protect access integrity; this may be the last active manager.',
  );
  String get cloudMutationServerError => _t('تعذر تنفيذ التغيير بسبب خطأ في السيرفر.', 'The server could not complete the change.');
  String get cloudMutationFailed => _t('تعذر تنفيذ التغيير. حاول مجدداً.', 'The change could not be completed. Try again.');
  String roleLabel(String code) => switch (code) {
    String value when isNativeImportedRole(value) => _t('صلاحيات مستوردة للشركة', 'Imported company permissions'),
    String value when value.startsWith('native:') => _t('دور محلي غير معتمد', 'Unverified local role'),
    'assistant_user' => _t('استخدام المساعد الذكي فقط', 'Assistant access only'),
    'chat_user' => _t('استخدام الدردشة فقط', 'Chat access only'),
    'admin' => _t('مدير', 'Admin'),
    'owner' => _t('مالك', 'Owner'),
    'manager' => _t('مدير شركة', 'Manager'),
    'catalog_manager' => _t('مدير الكتالوج', 'Catalog manager'),
    'order_manager' => _t('مدير الطلبات', 'Order manager'),
    'accountant' => _t('محاسب', 'Accountant'),
    'customer' => _t('عميل', 'Customer'),
    'inventory_manager' => _t('مدير المخزون', 'Inventory manager'),
    'credit_manager' => _t('مدير الائتمان', 'Credit manager'),
    'inventory' => _t('مسؤول مخزون', 'Inventory'),
    'purchasing' => _t('مسؤول مشتريات', 'Purchasing'),
    'sales' => _t('مبيعات', 'Sales'),
    'viewer' => _t('قارئ', 'Viewer'),
    _ => code,
  };
  String get selectCompanyForMembers => _t(
    'اختر شركة صراحةً لعرض أعضائها',
    'Select a company explicitly to view its members',
  );
  String get cloudMembersNetworkError => _t(
    'تعذر الاتصال بالسيرفر. لا تُجرى تغييرات الوصول دون اتصال.',
    'Server unavailable. Access changes cannot be made offline.',
  );
  String get cloudMembersUnauthorized => _t(
    'انتهت الجلسة أو يلزم تسجيل الدخول مجدداً.',
    'Session expired or sign-in is required.',
  );
  String get cloudMembersForbidden => _t(
    'لا تملك صلاحية قراءة أعضاء هذه الشركة.',
    'You cannot read members of this company.',
  );
  String get cloudMembersServerError => _t(
    'تعذر تحميل أعضاء الشركة بسبب خطأ في السيرفر.',
    'The server could not load company members.',
  );
  String get cloudMembersInvalidResponse => _t(
    'استجابة الأعضاء غير صالحة. أعد المحاولة.',
    'The member response is invalid. Retry the request.',
  );

  String permissionLabel(String code) => switch (code) {
    'screen:assistant' => _t('شاشة المساعد الذكي', 'Smart assistant screen'),
    'screen:chat' => _t('شاشة الدردشة', 'Chat screen'),
    'companies:manage' => _t(
      'إدارة الشركة والمستخدمين',
      'Manage company & users',
    ),
    'users:manage' => _t('إدارة المستخدمين والأدوار', 'Manage users & roles'),
    'catalog:read' => _t('عرض الكتالوج', 'View catalog'),
    'catalog:write' => _t('تعديل الكتالوج', 'Edit catalog'),
    'orders:create' => _t('إرسال طلب شراء', 'Submit a purchase order'),
    'orders:read' => _t('عرض الطلبات', 'View orders'),
    'orders:read:any' => _t(
      'عرض طلبات جميع العملاء',
      'View all customer orders',
    ),
    'orders:write' => _t('إدارة حالات الطلبات', 'Manage order statuses'),
    'inventory:write' => _t('تعديل المخزون', 'Edit inventory'),
    'purchasing:write' => _t('إدارة المشتريات', 'Manage purchasing'),
    'reports:read' => _t('قراءة التقارير', 'Read reports'),
    'accounting:read' => _t('قراءة المحاسبة', 'Read accounting'),
    'accounting:write' => _t('تعديل المحاسبة', 'Edit accounting'),
    'payments:write' => _t('تسجيل الدفعات', 'Record payments'),
    'customers:credit:apply' => _t(
      'طلب ائتمان العميل',
      'Apply for customer credit',
    ),
    'customers:credit:approve' => _t(
      'اعتماد ائتمان العملاء',
      'Approve customer credit',
    ),
    'marketplace:manage' => _t(
      'إدارة السوق والمصادر',
      'Manage marketplace & sources',
    ),
    'marketplace:approve' => _t(
      'اعتماد السوق والعروض',
      'Approve marketplace offers',
    ),
    'commissions:manage' => _t('إدارة العمولات', 'Manage commissions'),
    'screen:customers' => _t('إظهار العملاء', 'Show customers'),
    'screen:bank-accounts' => _t('إظهار البنوك والمحافظ', 'Show banks and wallets'),
    'screen:local-data' => _t('إظهار البيانات والنسخ الاحتياطي', 'Show data and backups'),
    'screen:catalog' => _t('إظهار شاشة المتجر', 'Show catalog screen'),
    'screen:cart' => _t('إظهار شاشة السلة', 'Show cart screen'),
    'screen:orders' => _t('إظهار شاشة الطلبات', 'Show orders screen'),
    'screen:notifications' => _t('إظهار الإشعارات', 'Show notifications'),
    'screen:account' => _t('إظهار الحساب', 'Show account screen'),
    'screen:accounting' => _t('إظهار المحاسبة', 'Show accounting screens'),
    'screen:payments' => _t('إظهار الدفع والتحصيل', 'Show payment screens'),
    'screen:inventory' => _t('إظهار المخزون', 'Show inventory screens'),
    'screen:purchasing' => _t('إظهار المشتريات', 'Show purchasing screens'),
    'screen:reports' => _t('إظهار التقارير', 'Show report screens'),
    'screen:marketplace' => _t('إظهار السوق', 'Show marketplace screens'),
    'screen:company-settings' => _t(
      'إظهار إعدادات الشركة',
      'Show company settings',
    ),
    'screen:permissions' => _t('إظهار الصلاحيات', 'Show permission screens'),
    'screen:customer-credit' => _t(
      'إظهار ائتمان العملاء',
      'Show customer credit',
    ),
    'screen:order-management' => _t(
      'إظهار إدارة الطلبات',
      'Show order management',
    ),
    'screen:approvals' => _t('إظهار الاعتمادات', 'Show approvals'),
    'screen:commissions' => _t('إظهار العمولات', 'Show commissions'),
    _ => code,
  };

  String permissionDescription(String code) => switch (code) {
    'companies:manage' => _t('تعديل بيانات الشركة وإدارة إعداداتها وأعضائها المحليين.', 'Edit company details, settings, and local members.'),
    'users:manage' => _t('إدارة العضويات والأدوار المسموح بها عبر المسار المعتمد.', 'Manage memberships and allowed roles through the authorized flow.'),
    'catalog:read' => _t('قراءة أصناف الكتالوج وتفاصيلها المتاحة محلياً.', 'Read catalog items and details available locally.'),
    'catalog:write' => _t('إنشاء أصناف الكتالوج وتحديثها وإدارة أسعارها.', 'Create and update catalog items and manage their prices.'),
    'orders:read' => _t('عرض طلبات الشركة المتاحة ضمن نطاقها.', 'View orders available within the company scope.'),
    'orders:read:any' => _t('عرض طلبات جميع العملاء ضمن النطاق المصرّح.', 'View all customer orders within the authorized scope.'),
    'orders:create' => _t('إرسال مشتريات العميل للمراجعة دون صلاحية اعتمادها.', 'Submit purchases for review without approval authority.'),
    'orders:write' => _t('تحديث حالة الطلب وإجراء عمليات إدارته.', 'Update order status and perform order-management actions.'),
    'inventory:write' => _t('إدارة المستودعات وحركات وكميات المخزون.', 'Manage warehouses, stock movements, and quantities.'),
    'purchasing:write' => _t('إنشاء مستندات المشتريات وإدارتها.', 'Create and manage purchasing documents.'),
    'reports:read' => _t('قراءة التقارير المتاحة للشركة.', 'Read reports available to the company.'),
    'accounting:read' => _t('عرض السجلات والملخصات المحاسبية.', 'View accounting records and summaries.'),
    'accounting:write' => _t('إنشاء القيود والسجلات المحاسبية وتعديلها.', 'Create and edit accounting entries and records.'),
    'payments:write' => _t('تسجيل الدفعات والتحصيلات المصرّح بها.', 'Record authorized payments and collections.'),
    'customers:credit:apply' => _t('تقديم طلب ائتمان عميل دون اعتماده تلقائياً.', 'Submit a customer-credit request; this does not approve it.'),
    'customers:credit:approve' => _t('مراجعة واعتماد طلبات ائتمان العملاء.', 'Review and approve customer-credit requests.'),
    'marketplace:manage' => _t('إدارة مصادر وعروض السوق المتاحة.', 'Manage available marketplace sources and offers.'),
    'marketplace:approve' => _t('اعتماد عروض السوق وفق الصلاحيات المقررة.', 'Approve marketplace offers under the assigned authority.'),
    'commissions:manage' => _t('إدارة قواعد وحسابات العمولات.', 'Manage commission rules and calculations.'),
    _ when code.startsWith('screen:') => _t('إتاحة ظهور الشاشة فقط؛ لا تمنح وحدها صلاحية تنفيذ عملياتها.', 'Makes the screen visible only; it does not grant permission to perform its operations.'),
    _ => _t('تحدد هذه الصلاحية العملية المرتبطة بمفتاحها فقط.', 'This permission covers only the operation identified by its key.'),
  };
}
