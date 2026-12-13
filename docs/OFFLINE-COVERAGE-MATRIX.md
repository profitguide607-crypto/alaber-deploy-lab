# مصفوفة تغطية Offline — AlABER

**تاريخ الجرد:** 2026-10-19
**المرجع:** `main@bde960e`
**قاعدة القرار:** لا تُعد الوحدة مكتملة إلا بواجهة حقيقية، كتابة SQLite، migration، Outbox عند اللزوم، adapter خادم، واختبار مناسب.

## ملخص الحالة

| المؤشر | النتيجة |
|---|---:|
| المسارات الرئيسية المفحوصة | 22 |
| الشاشات/الواجهات الفعلية | 20+ |
| مستودعات الميزات | 14 |
| وحدات Offline مكتملة بدليل تشغيل فعلي | 0 |
| وحدات فيها cache أو pending جزئي | معظم الوحدات |
| Online-only مصرح بها | Connect/WhatsApp والموصلات الخارجية |

## المصفوفة

| المكوّن | الشاشة/المسار | العمليات المرئية الحالية | الجداول المحلية الحالية | repository المحلي | Outbox | adapter الخادم | الاختبارات | الحالة |
|---|---|---|---|---|---|---|---|---|
| الهوية | `/sign-in` | تسجيل الدخول/التسجيل عبر API | لا يوجد users/auth محلي | `AuthRepository` API-first | لا | `/auth/*` | sign-in widget | **P0 غير مرتبط** |
| الجلسات | `/account/sessions` | عرض/إلغاء جلسات | لا يوجد projection محلي | `AuthRepository` | لا | `/auth/sessions` | sessions widget | Online-only جزئي |
| المتجر | `/catalog` | قائمة/بحث/فلاتر/تفاصيل | `entity_records`, `cache_entries` | `CatalogRepository` | لا للقراءة | catalog API | repository tests | جزئي؛ cache fallback |
| التصنيفات | `/categories` | عرض فقط عبر StoreScreen | `entity_records` عام | `CatalogRepository`/admin | جزئي | `admin_category` | غير كافٍ | **CRUD ناقص** |
| تفاصيل المنتج | `/product/:slug` | قراءة التفاصيل | `entity_records(product_detail)` | `CatalogRepository` | لا | catalog API | repository tests | جزئي؛ لا إنشاء محلي |
| إدارة الكتالوج | `/admin/catalog` | إنشاء/تعديل بعض المنتجات والتصنيفات والأسعار والصور | `entity_records` عام | `CatalogAdminRepository` | جزئي | `admin_product`, `admin_category` | forms tests | جزئي؛ API-first وحذف ناقص |
| المخزون | `/admin/inventory` | استلام/تعديل/حركات/تقييم | `entity_records` عام | `InventoryAdminRepository` | نعم لبعض الكتابات | `inventory_receipt`, `inventory_adjustment` | repository tests | جزئي؛ لا دفتر/رصيد محلي واضح |
| الحسابات | `/admin/accounts` | قراءة دليل الحسابات | لا جداول accounts/journal | `ChartOfAccountsRepository` | لا CRUD | قراءة API فقط | لا اختبار CRUD | **غير مكتمل** |
| البنوك | `/admin/banks` | قائمة/إنشاء/تفعيل | `entity_records(bank_account)` | `BankAccountsRepository` | جزئي | `bank_account` | محدود | جزئي؛ تعديل/حذف ناقص |
| التحصيل | `/admin/collections` | تسجيل قبض وعرض فواتير | `entity_records(payment_receipt)` | `CustomerCollectionsRepository` | نعم | `receipt`/`payment_receipt` | repository test | جزئي؛ لا أثر محاسبي محلي كامل |
| العملاء | `/admin/customers` | كشف حساب وقراءة العملاء | cache/projection عام | `CustomerStatementRepository` | لا CRUD | reporting/customer API | repository test | جزئي؛ لا CRUD محلي |
| مراكز التكلفة | `/admin/cost-centers` | إنشاء/تخصيص/صلاحيات | `entity_records(cost_center)` | `CostCenterAdminRepository` | جزئي | `cost_center`, `cost_assignment`, `cost_access` | repository test | جزئي؛ علاقات محلية ناقصة |
| التقارير | `/admin/reports` | تقارير مالية وتصدير | `entity_records(financial_report)` | `FinancialReportsRepository` | لا | reports API | result/repository tests | **غير Offline**؛ يعرض cache فقط |
| المشتريات | `/admin/purchasing` | طلب/استلام/مرتجع/دفع/كشف مورد | `entity_records` عام | `PurchasingRepository` | نعم لبعض العمليات | `purchase_operation`, `purchase_receipt`, `supplier_payment` | repository/server tests | جزئي؛ لا أثر مخزني/محاسبي محلي |
| السلة | `/cart` | إضافة/حذف/checkout | `entity_records(cart_line)` | `CommerceRepository` | `cart_line`/`order` | commerce sync applier | commerce tests | جزئي؛ عقد offline غير مكتمل |
| الطلبات | `/orders` | قائمة/تفاصيل/تغيير حالة | `entity_records(order)` | `CommerceRepository` | order | commerce sync applier | limited | جزئي؛ لا دورة محلية كاملة |
| الحساب | `/account` | ملف/إعدادات/تسجيل خروج | session storage فقط | session providers | لا | auth API | widget/session tests | جزئي؛ لا profile محلي كامل |
| Connect | `/admin/connect` | إعداد/محادثة/مساعد | لا بيانات محلية مقصودة | `ConnectRepository` | assistant message فقط | Connect API | models/repository tests | **Online-only** |
| Marketplace | `/admin/marketplace` | استعراض مصادر/عروض | cache عام | `MarketplaceRepository` | لا CRUD مكتمل | marketplace API | repository tests | Online/جزئي؛ القرار المنتجى مطلوب |
| الغلاف/التوجيه | `/loading`, shell | توجيه وحالة تحميل | `app_settings` وإعدادات العرض | `appRouterProvider` | لا | session/API | responsive/widget | جزئي؛ التهيئة المحلية ما زالت ناقصة |
| إعدادات الشبكة | `/account/network-settings` | Hybrid/Offline/Online-only، دور الجهاز، الجهاز الرئيسي، السحابة، Automatic/Wi‑Fi/mobile/Bluetooth | `app_settings` | `NetworkSettingsController` | لا | توجيه main server/terminal مبدئي | database persistence مضاف؛ widget مطلوب | **منفذ جزئياً**؛ mobile تلقائي عبر OS، Bluetooth/coordinator/config distribution غير مكتمل |
| المزامنة | runtime دوري | push/pull كل 30 ثانية بعد session في Hybrid | `sync_operations`, `sync_conflicts`, `sync_metadata` | `SyncEngine` | بنية عامة | `SyncDomainApplier` | sync engine tests | **تحسن**؛ السياسة محفوظة، adapters/عزل/كل projections ما زالت ناقصة |
| سجل الجهاز الرئيسي والطرفيات | `/devices/*` | تسجيل البرنامج والجهاز، heartbeat، إعدادات coordinator، قائمة الأجهزة | `program_coordinators`, `program_devices` | `DeviceService` | نعم؛ migration `037_program_devices` | `DeviceController` | schema test مضاف؛ API acceptance مطلوب | **منفذ جزئياً**؛ لا server-to-cloud worker أو توزيع إعدادات موقعة بعد |

## الجداول المثبتة في SQLite الحالية

`cache_entries`, `sync_metadata`, `sync_operations`, `sync_conflicts`, `entity_records` فقط. التخزين العام JSON لا يثبت schema أعمال أو foreign keys أو استعلامات تقارير. لذلك لا يجوز وسم الكيانات أعلاه بأنها CRUD Offline مكتملة.

## قرار المرحلة صفر

- الجرد مكتمل على الملفات والroutes والمستودعات الظاهرة في `app/lib` وعقد المزامنة في `server/src/sync`.
- لا يبدأ إعلان الإغلاق أو بناء APK نهائي قبل تنفيذ schema الأعمال، Local Auth، وضع Offline محفوظ، CRUD محلي، ومصفوفة sync مكتملة.
- Connect/WhatsApp يبقى Online-only ولا يجوز أن يمنع وظائف SQLite المحلية.
