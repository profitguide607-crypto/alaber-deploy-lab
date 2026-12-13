# التدقيق التقني العميق لوضع Offline وSQLite — 2026-10-19

## الخلاصة التنفيذية

لا يمكن إعلان أن التطبيق يعمل Offline بنسبة 100% في جهاز المدير أو تطبيق العميل في الحالة الحالية. الموجود هو طبقة SQLite عامة للتخزين المحلي و`outbox` مع fallback جزئي، وليس قاعدة تشغيل محلية كاملة لكل مجالات النظام. كما أن `SyncEngine` موجود كمنسق ويدعم العقد الخادمي، لكنه غير موصول بمزود Dio/مؤقت/دورة حياة التطبيق، وبعض أنواع العمليات المحلية لا يدعمها `SyncDomainApplier`.

تم تنفيذ إصلاحين آمنين أثناء التدقيق:

1. إضافة مستودع وشاشة قراءة لشجرة الحسابات مع حفظها في SQLite بعد أول تحميل Online.
2. إصلاح payload عملية checkout في Dart، وإكمال company/warehouse/variant/idempotency داخل payload عمليات المخزون المحلية.

هذه الإصلاحات لا تغيّر نتيجة الجاهزية العامة: الجاهزية الإنتاجية Offline ما زالت **غير مكتملة**.

## شجرة الحسابات والحسابات

### ما كان موجودًا

- الخادم يملك `GET /v1/companies/:companyId/accounts` ويرجع دليل الحسابات من SQLite المركزية.
- خدمات المحاسبة تستخدم الحسابات فعليًا عند ترحيل القيود.
- Flutter لم يكن يملك repository أو شاشة مخصصة لشجرة الحسابات.
- قاعدة SQLite المحلية لا تحتوي جدولًا محاسبيًا مخصصًا؛ كانت البيانات المحفوظة عبر `entity_records` العامة فقط.

### ما أضيف

- `ChartOfAccountsRepository` يحفظ الحسابات محليًا تحت النوع `ledger_account`.
- `ChartOfAccountsScreen` للعرض من SQLite عند فشل الاتصال.
- المسار `/admin/accounts` ومدخل محمي بصلاحية `accounting:read`.

### الحد المتبقي

- لا توجد كتابة محلية لشجرة الحسابات؛ وهذا مقبول لأن تعديل دليل الحسابات غير متاح كعقد Flutter الحالي.
- لا توجد قاعدة محلية للقيود اليومية أو أرصدة الحسابات أو الإقفالات.
- التقارير المحلية تعتمد على snapshot سبق تحميله، ولا تستطيع إعادة احتساب Trial Balance أو P&L أو Balance Sheet من عمليات Offline جديدة.
- لا يجوز اعتبار شاشة الشجرة وحدها نقلًا كاملًا للمحاسبة.

## مصفوفة التغطية الفعلية

| المجال | قراءة Offline | كتابة Offline | مزامنة خادمية | الحكم |
|---|---:|---:|---:|---|
| شجرة الحسابات | نعم بعد cache | غير متاح في العقد | غير مطلوب حاليًا | جزئي آمن |
| الحسابات البنكية | نعم بعد cache | pending لبعض الإنشاء/التفعيل | غير مدعوم في `SyncDomainApplier` | فجوة |
| القبض | فواتير محفوظة فقط | pending | `payment_receipt` مدعوم | يحتاج snapshot/ledger محلي |
| المخزون | snapshots للتقييم والحركات | pending | `inventory_receipt` و`inventory_adjustment` مدعومان | لا يوجد ledger محلي كامل |
| القيود اليومية | لا | لا | غير مدعومة | فجوة حرجة |
| السلة | snapshot | pending لبعض التغييرات | `cart_line` غير مدعوم | فجوة |
| الطلبات | snapshot | pending checkout/status | `order` غير مدعوم | فجوة حرجة |
| العناوين | snapshot | pending إنشاء | `address` غير مدعوم | فجوة |
| الكتالوج العميل | cache محدود | لا | غير مدعوم لكتابات العميل | الأسعار والمخزون ليسا قاعدة محلية كاملة |
| كتالوج الإدارة | fallback/queued جزئي | pending | `admin_product/category` غير مدعوم | فجوة |
| المشتريات | snapshot | pending | `purchase_receipt` و`supplier_payment` مدعومان | إنشاء/اعتماد الأمر غير مدعوم |
| السوق | snapshots للقوائم والمصادر | لا توجد كتابات أساسية | لا حاجة حالية | قراءة فقط |
| Connect | status/config cache | pending | غير مدعوم | خدمة خارجية لا تعمل Offline فعليًا |
| التقارير المالية | آخر تقرير محفوظ | لا | لا تعيد الحساب محليًا | snapshot فقط |

## نتائج جرد العمليات المحلية

الأنواع التي تضعها Flutter في الطابور تشمل:

`address`, `cart_line`, `order`, `admin_category`, `admin_product`, `inventory_receipt`, `inventory_adjustment`, `bank_account`, `receipt`, `assistant_message`, `connect_config`, `purchase_operation`, `cost_center`, `cost_assignment`, `cost_access`.

الأنواع التي يدعمها الخادم حاليًا عبر `SyncDomainApplier` فقط:

`inventory_receipt`, `inventory_adjustment`, `payment_receipt`, `purchase_receipt`, `supplier_payment`.

إذًا معظم العناصر الموجودة في outbox ستفشل عند المزامنة ما لم تُضف adapters للمجالات المتبقية. كما أن Connect والمساعد وخدمات الحساب البنكي ليست خدمات Offline مكتفية ذاتيًا.

## مشكلات التوافق المكتشفة

- قبل الإصلاح كان payload المخزون المحلي لا يحتوي دائمًا `companyId` و`warehouseId` و`variantId` و`idempotencyKey` التي يحتاجها الخادم.
- `SyncEngine` المحلي لا يزال مجرد class قابل للحقن؛ لا يوجد Provider أو استدعاء دوري في lifecycle التطبيق.
- أغلب repositories تبدأ بمحاولة Dio ثم تستخدم SQLite عند الفشل. هذا fallback، وليس Offline-first؛ لذلك لا يمكن ضمان عمل النظام بدون شبكة من أول تشغيل أو بعد تثبيت جديد.
- بعض الشاشات تحتاج بيانات سابقة حتى تظهر؛ SQLite لا تُملأ من seed رسمي كامل لجهاز المدير.
- ملفات الفواتير PDF/ESC-POS تعتمد مباشرة على API ولا يوجد cache/renderer محلي.
- التقارير والتسويات المالية لا تعاد محليًا من journal ledger.
- قاعدة العميل وقاعدة المدير لا تملكان بعد بروتوكول pairing/discovery موثقًا أو قناة LAN مكتملة.

## الحكم النهائي

### جهاز المدير

ليس Offline 100%. يستطيع عرض أجزاء سبق تحميلها وتنفيذ بعض العمليات التي تُخزن في outbox، لكن لا يملك بعد ledger محليًا كاملًا لشجرة الحسابات والقيود والمخزون والقبض، ولا مزامنة تلقائية مكتملة لكل أنواع العمليات.

### تطبيق العميل

ليس Offline 100%. يستطيع العمل محليًا في السلة وبعض الطلبات بعد توفر البيانات، لكن الطلبات والعناوين وتغييرات الحالة والقائمة الكاملة للعمليات غير مربوطة كلها بموزع المجال الخادمي.

### المزامنة

طبقة الخادم تتحقق من token، نطاق الشركة عبر خدمات المجال، وصلاحيات المجال، وتستخدم idempotency داخل الخدمات. لكن لا توجد بعد adapters لكل outbox، ولا سياسة تسوية لكل تعارض، ولا اختبار end-to-end من جهازين.

## المطلوب قبل إعلان الجاهزية

1. إضافة schema محلي فعلي للمحاسبة: accounts, journal_entries, journal_lines, balances, inventory ledger, receipts, payments.
2. نقل الكتابات من fallback إلى local-first وإنشاء outbox بعقود موحدة لكل مجال.
3. إضافة adapters للطلبات والعناوين والسلة والكتالوج والبنوك والمشتريات والإدارة والموصلات.
4. ربط `SyncEngine` بـDio Transport وProvider ودورة lifecycle مع retry/backoff وقفل جهاز واحد.
5. تنفيذ seed/bootstrap آمن لجهاز المدير دون بيانات Demo أو صلاحيات مخففة.
6. تنفيذ تسوية التعارضات بحسب المجال، مع منع التسوية التلقائية للقيود والقبض والدفع.
7. إضافة اختبارات انقطاع، إعادة تشغيل، تكرار، تعارض، وإغلاق التطبيق أثناء transaction على Android وWindows/Web.
8. إعادة بناء تطبيق المدير والعميل وتشغيل Flutter analyze/test/build ثم اختبار smoke فعلي.

## الملفات التي تغيرت أثناء التدقيق

- `app/lib/features/accounting/chart_of_accounts_repository.dart`
- `app/lib/features/accounting/chart_of_accounts_screen.dart`
- `app/lib/app/app.dart`
- `app/lib/features/orders/account_screen.dart`
- `app/lib/features/cart/commerce_repository.dart`
- `app/lib/features/catalog/inventory_admin_repository.dart`

لا يمثل هذا التقرير موافقة إنتاجية؛ بل يمنع إعلانًا غير دقيق عن جاهزية Offline 100%.
