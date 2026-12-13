# جرد الشاشات والفجوات غير المرتبطة Offline

**التاريخ:** 2026-10-19  
**النطاق:** Flutter app الحالي في commit `ec9c9ab`  
**طريقة الفحص:** مطابقة routes والشاشات مع repositories وعمليات SQLite وOutbox واستدعاءات Dio.  
**الحكم العام:** التطبيق الحالي يحتوي طبقة fallback محلية في عدد من المستودعات، لكنه ليس Offline-first مكتملًا. معظم الوظائف تبدأ بطلب API ثم تستخدم cache أو تسجل pending عند فشل الاتصال. هذا لا يساوي تشغيلًا محليًا كاملًا.

## مقياس التصنيف

| التصنيف | المعنى |
|---|---|
| **غير مرتبط** | لا يوجد مصدر SQLite/CRUD محلي حقيقي، أو الشاشة لا تعمل دون API/جلسة خادم. |
| **جزئي** | توجد cache أو قراءة محلية أو Outbox لبعض العمليات، لكن لا توجد دورة CRUD محلية كاملة أو لا يمكن إنشاء البيانات الأساسية محليًا. |
| **مرتبط جزئيًا بالمزامنة** | توجد كتابة إلى `sync_operations`، لكن لا يوجد projection محلي مكتمل أو لا يثبت أن كل أزرار الشاشة تحفظ وتستعيد محليًا. |
| **مرتبط Offline** | القراءة والكتابة والـCRUD والاحتفاظ بعد إعادة التشغيل وOutbox والاختبارات موجودة فعليًا. لا توجد وحدة حالية يمكن اعتمادها بهذا التصنيف من الفحص الساكن وحده. |

## الملخص التنفيذي

- عدد مسارات المدير/الطرفية المفحوصة: **19 مسارًا رئيسيًا**.
- عدد الشاشات الفعلية المفحوصة: **19 شاشة/واجهة** تقريبًا، إضافة إلى الغلاف والمساعد.
- عدد مستودعات الميزات المفحوصة: **أكثر من 15 مستودعًا**.
- وحدات يمكن اعتبارها Offline مكتملة من الكود الحالي: **0**.
- وحدات فيها fallback/cache أو pending جزئي: أغلب وحدات الكتالوج والسلة والمخزون والمحاسبة والمشتريات والتقارير.
- أكبر فجوة مانعة: **لا توجد شاشة تهيئة محلية لإنشاء شركة ومدير ومستودع وبيانات الأساس**.
- أكبر فجوة محاسبية: **التقارير والقوائم المحاسبية تقرأ نتيجة API محفوظة، ولا تُنتج محليًا من دفتر محلي متكامل**.
- أكبر فجوة مزامنة: `pending()` يكتب entity وOutbox لبعض العمليات، لكن لا توجد مصفوفة كاملة تثبت أن كل عمليات UI لها adapter وpull projection واختبار.

## الجرد التفصيلي للمسارات والشاشات

| المسار/الشاشة | المصدر الحالي | الحالة Offline | الفجوات المانعة | الإجراء المطلوب |
|---|---|---|---|---|
| `/sign-in` — تسجيل الدخول | `AuthRepository` يستعمل `/auth/login` و`/auth/register` و`/auth/me` | **غير مرتبط** في الوضع الطبيعي؛ وضع المراجعة يتجاوز الشاشة بدل تنفيذ دخول محلي | لا يوجد إنشاء مدير/شركة محلي حقيقي، ولا كلمة مرور محلية، ولا جدول مستخدمين/صلاحيات كامل | إضافة Local Auth وتهيئة أول تشغيل، ثم جعل Online اختيارياً |
| `/account/sessions` — الجلسات | `AuthRepository.sessions/revokeSession` | **غير مرتبط** | يعتمد كليًا على API وإدارة refresh sessions | عرض “الجهاز المحلي” Offline، وتعطيل إدارة الجلسات السحابية مع توضيح Online-only |
| `/catalog` — المتجر | `CatalogRepository.products/companies/...` | **جزئي** | يبدأ API؛ عند عدم وجود cache تكون القائمة فارغة. لا توجد إضافة شركة/بيانات أولية من الواجهة | جداول محلية حقيقية، CRUD شركة/فرع/مستودع، وقراءة SQLite أولًا |
| `/categories` — التصنيفات | يعيد استخدام `StoreScreen` | **جزئي/غير مكتمل** | لا توجد إدارة تصنيفات كاملة في شاشة المتجر؛ createCategory موجود في admin repository فقط ولا يثبت دورة العرض والتعديل والحذف | شاشة تصنيفات CRUD محلية مع جدول وتصنيف Outbox |
| `/product/:slug` — تفاصيل المنتج | `CatalogRepository.product` يخزن `product_detail` عند نجاح API | **جزئي** | تفاصيل المنتج لا تُنشأ محليًا من البداية؛ تعتمد على cache سابق | projection محلي موحد مرتبط بمنتج ومتغيراته وصوره وأسعاره |
| `/admin/catalog` — إدارة الكتالوج | `CatalogAdminRepository` | **جزئي** | create/update تعمل محليًا عند Dio failure، لكن لا توجد دورة حذف منتج كاملة، ولا ضمان أن كل قوائم drafts/recipes/images/prices/publish تُحدّث SQLite محليًا بشكل كامل | تحويل repository إلى SQLite-first، إضافة delete لكل الكيانات، وعرض pending/local state |
| `/admin/inventory` — إدارة المخزون | `InventoryAdminRepository` | **جزئي** | قراءات warehouse/valuation/variants/movements/audit هي API ثم cache. write يسجل pending، لكن لا توجد محاسبة/رصيد محلي مشتق كامل ولا شاشة إنشاء شركة | إنشاء جداول المخزون والحركات والأرصدة، وتطبيق receipt/adjustment محليًا transactionياً |
| `/admin/accounts` — دليل الحسابات | `ChartOfAccountsRepository` | **جزئي ضعيف** | يحتوي قراءة accounts فقط؛ لا create/update/delete، ولا دفتر حسابات محلي، ولا قيود محلية | إضافة جداول accounts/journal/journal_lines وCRUD وقواعد التوازن |
| `/admin/banks` — الحسابات البنكية | `BankAccountsRepository` | **جزئي** | القائمة/create وsetActive فيها fallback، لكن لا delete/update كامل ولا projection محلي واضح لكل العمليات | CRUD محلي كامل وربط الحساب البنكي بالتحصيل والقيود وOutbox |
| `/admin/collections` — تحصيلات العملاء | `CustomerCollectionsRepository` | **جزئي ضعيف** | الفواتير المفتوحة تقرأ cache، وتسجيل القبض يدخل pending فقط؛ لا إنشاء عميل/فاتورة محليًا ولا تطبيق القبض على رصيد محلي | جداول العملاء والفواتير والتحصيلات وتحديث الأرصدة محليًا |
| `/admin/customers` — كشف العملاء | `CustomerStatementRepository` | **جزئي/قراءة cache** | companies/customers/statements تعتمد API ثم تخزن projection؛ لا CRUD للعملاء ولا بناء كشف من حركات محلية | إضافة شاشة إدارة العملاء والقيود/الفواتير والحركات، وتوليد statement محليًا |
| `/admin/cost-centers` — مراكز التكلفة | `CostCenterAdminRepository` | **جزئي** | list/cache وcreate/assign/access تسجل pending، لكن لا projection محلي متكامل ولا refresh مضمون بعد العملية ولا CRUD كامل | جداول مراكز التكلفة والتخصيص والصلاحيات مع CRUD محلي |
| `/admin/reports` — التقارير المالية | `FinancialReportsRepository` | **غير مرتبط وظيفيًا** رغم وجود cache | التقرير يُطلب من `/reports/consolidated/...`؛ Offline يعيد تقريرًا محفوظًا فقط، ولا يحسب Trial Balance/P&L/Balance Sheet محليًا | بناء محرك تقارير محلي من ledger/inventory/sales/purchases، وتخزين export محلي |
| `/admin/purchasing` — المشتريات | `PurchasingRepository` | **جزئي ضعيف** | partners/orders/statements cache؛ create/receive/return/operations pending دون دورة محلية كاملة للطلب والاستلام والأثر المخزني | جداول الموردين وأوامر الشراء والاستلام والمرتجع والحركات المحلية |
| `/admin/marketplace` — Marketplace | `MarketplaceRepository` | **جزئي قراءة فقط** | listings/sources cache فقط؛ لا إنشاء أو تعديل أو حذف محلي، وبعض البيانات خارج قاعدة الأعمال | تحديد ما هو Online-only، أو إضافة CRUD محلي إذا كان ضمن نطاق المدير |
| `/admin/connect` — Connect/WhatsApp | `ConnectRepository` | **Online-only جزئي** | status cache، chat يسجل رسالة pending، بيانات WhatsApp لا تُخزن Offline عمدًا | إبقاؤه Online-only بوضوح؛ لا يسمح بفشل Connect بمنع بقية Offline |
| `/cart` — السلة | `CommerceRepository` | **جزئي** | العناوين/cart lines/orders لها local store وpending، لكن checkout والطلب يحتاجان نموذجًا محليًا كاملًا، والمنتجات نفسها قد تكون فارغة | سلة محلية مستقلة، pricing/stock local، checkout محلي بحالة pending، ثم sync |
| `/orders` — الطلبات | `CommerceRepository` | **جزئي** | القائمة والتفاصيل API ثم local projection؛ لا إنشاء بيانات الطلب من واجهة محلية مستقلة ولا ضمان كل الحالات محليًا | جداول orders/order_lines/status history وتغيير حالة محلي مضبوط |
| `/orders/:orderId` — تفاصيل الطلب | `CommerceRepository` | **جزئي** | تحديث الحالة pending، لكن الطباعة والتنزيل تعتمد API، والتفاصيل قد لا توجد دون cache | تفاصيل محلية كاملة، print/export محلي عند الإمكان، وOnline-only واضح للتنزيل الخارجي |
| `/account` — الحساب | Session/Account UI | **جزئي** | الحساب يعتمد Session/API، ولا يوجد ملف مستخدم/شركة محلي قابل للتعديل كاملًا | Local profile/settings/permissions مع حفظ SQLite أو secure storage حسب الحساسية |
| `/` و`/loading` والغلاف | Router/SyncRuntime | **جزئي** | حالة loading مرتبطة بـsessionProvider؛ وضع المراجعة يتجاوز login بدل تهيئة حقيقية؛ SyncRuntime مرتبط بـDio | Router محلي أولًا، وإيقاف SyncRuntime تمامًا في Offline، مع حالة صريحة في الإعدادات |

## الجرد بحسب المستودعات

### `CatalogRepository`

يخزن شركات وعملات وتصنيفات ومستودعات وعلامات ومنتجات وتفاصيل المنتجات بعد نجاح API، ثم يستخدمها عند فشل الشبكة. هذه **cache fallback** وليست قاعدة تشغيل كاملة. لا توجد عمليات محلية لإنشاء الشركة أو العملة أو المستودع من هذا المستودع، ولا يوجد مصدر محلي أولي يسمح ببدء النظام من الصفر.

### `CatalogAdminRepository`

أقرب المستودعات إلى Offline، لأنه يستخدم `OfflineRepositorySupport.pending()` عند فشل API. لكنه ما زال API-first، وبعض العمليات مثل create category/product لا تحدث projection محلية مكتملة بنفس دورة الإدخال، كما أن delete product غير موجود، وdrafts/recipes/images/prices/publish تحتاج مصفوفة محلية واختبارات إعادة فتح.

### `InventoryAdminRepository`

يخزن قراءات مؤقتة ويضع write operations في Outbox عند فشل API. المشكلة أن `warehouse` و`inventory_receipt` و`inventory_adjustment` لا تتحول إلى نظام أرصدة وحركات محلي كامل، ولا توجد ضمانات أن valuation والتقارير ستتغير محليًا بعد الاستلام أو التعديل.

### `ChartOfAccountsRepository`

لا يقدم إلا قراءة دليل الحسابات مع cache محلي. لا يوجد CRUD ولا قيود محاسبية محلية. لذلك لا يمكن اعتبار الحسابات أو التقارير Offline.

### `CustomerCollectionsRepository`

تسجيل القبض يُرسل إلى pending عند انقطاع الاتصال، لكن لا توجد فاتورة أو عميل أو رصيد أو حركة قبض محلية متكاملة. النتيجة أن زر التحصيل قد يحفظ عملية معلقة، لكنه لا يعرض أثرها المحاسبي الكامل Offline.

### `FinancialReportsRepository`

يحفظ ناتج التقرير من API في `financial_report` ويعيده عند انقطاع الاتصال. هذا يعني عرض آخر نسخة محفوظة فقط، وليس بناء التقرير من قاعدة البيانات المحلية. هذه فجوة مانعة إذا كان المطلوب تقارير Offline حقيقية.

### `PurchasingRepository`

يخزن قوائم الموردين وأوامر الشراء وكشوف الموردين عند نجاح API، ويضع عمليات الكتابة في Outbox عند الانقطاع. لا يوجد projection محلي كافٍ لتحديث المخزون والحسابات والرصيد بعد الشراء.

### `MarketplaceRepository` و`ConnectRepository`

هما أقرب إلى وظائف خارجية/سحابية. يجب إما عزلهما صراحة كـOnline-only، أو تنفيذ نطاق Offline واضح لهما. لا يجوز أن تكون واجهاتهما ظاهرة كأنها تعمل محليًا بينما هي تنتظر API.

## فجوات قاعدة البيانات المحلية

القاعدة الحالية تحتوي على جداول عامة:

- `entity_records`.
- `sync_operations`.
- `sync_conflicts`.
- `sync_metadata`.
- `cache_entries`.

هذه الجداول تصلح كبنية نقل وprojection أولية، لكنها لا تعادل schema أعمال كاملة. لا توجد في `LocalDatabase` جداول أعمال واضحة للشركات والمستخدمين والحسابات والعملاء والموردين والفواتير والقيود والمخزون. تخزين JSON عام داخل `entity_records` لا يكفي وحده لضمان العلاقات والقيود المحاسبية والاستعلامات والتقارير.

## فجوات المزامنة

يوجد Outbox عام وlease/retry/dead-letter، وهذا جيد كبنية أولية. لكن الفحص يثبت وجود أنواع محلية كثيرة مثل `ledger_account`, `bank_account`, `receipt`, `inventory_receipt`, `purchase_operation`, `financial_report`, `market_listing` وغيرها، ولا يثبت من Flutter وحده أن لكل نوع:

1. adapter خادم مطابق.
2. contract DTO مطابق.
3. تطبيق pull إلى SQLite.
4. idempotency واختبار تكرار.
5. عزل company scope.
6. تحديث provider والشاشة بعد التطبيق.

يجب إنشاء `OFFLINE-SYNC-MATRIX.md` قبل الإغلاق، وعدم قبول أي نوع outbox دون صف مكتمل في المصفوفة.

## أهم الفجوات المانعة حاليًا

1. لا توجد تهيئة محلية حقيقية لإنشاء مدير وشركة عند أول تشغيل.
2. شاشة تسجيل الدخول المحلية غير موجودة كمسار مستقل؛ وضع المراجعة يتجاوزها بحساب ثابت.
3. لا توجد شاشة إدارة شركات محلية.
4. لا توجد دورة إنشاء مستودع محلية مكتملة من أول قاعدة فارغة.
5. الكتالوج يعتمد على cache أو API ولا يبدأ ببيانات قابلة للإدخال من الواجهة بشكل شامل.
6. المحاسبة ليست Offline؛ دليل الحسابات قراءة فقط، والتقارير API/cache.
7. العملاء والموردون والفواتير والأرصدة ليست جداول محلية أعمال متكاملة.
8. عمليات المخزون لا تنتج أرصدة وتقارير محلية مكتملة.
9. المشتريات لا تطبق أثرها المحلي الكامل على المخزون والحسابات.
10. بعض الأزرار تسجل pending دون أن تعرض projection محلية مكتملة أو نتيجة قابلة للاستمرار.
11. لا توجد تغطية تكاملية تثبت كل شاشة مع إغلاق التطبيق وفتح التطبيق ووضع الطيران.
12. لا يمكن اعتماد `43/43` اختبارًا قديمًا كدليل Offline شامل؛ هذه الاختبارات لا تغطي جميع الوحدات أعلاه.

## الأولوية التنفيذية

### P0 — قبل أي APK جديد

تنفيذ Local Auth وتهيئة أول شركة ومدير، إضافة وضع Offline/Online محفوظ، ومنع كل Dio في Offline. بعد ذلك إنشاء schema/migrations للأعمال الأساسية: companies, users, warehouses, customers, suppliers, products, accounts, journal, inventory, purchases, sales, orders.

### P1 — الوظائف التي يجب أن تعمل من أول فحص

الشركات، المستودعات، العملاء، الموردون، التصنيفات، الوحدات، المنتجات، دليل الحسابات، القيود، الحسابات البنكية، المخزون، المشتريات، المبيعات، السلة، الطلبات، والتحصيلات. لكل واحدة CRUD محلي واختبار persistence.

### P2 — المحاسبة والتقارير والمزامنة

تطبيق قواعد المحاسبة والرصيد والتكلفة والتقارير محليًا، ثم ربط كل mutation بالـOutbox وكل نوع Adapter بالمزامنة، مع اختبارات idempotency والعزل والتعارض.

### P3 — الخدمات الخارجية

Connect وWhatsApp وMarketplace الخارجي إما Online-only موضح بوضوح، أو تنفيذ نطاق Offline كامل لها. لا يجوز تركها في حالة رمادية.

## الحكم النهائي الحالي

**التقييم الحالي للارتباط Offline: 3/10 كبنية fallback، وليس 10/10 كتطبيق Offline.**

يوجد أساس مفيد: SQLite عامة، cache، Outbox، retry، وبعض projections. لكن لا يمكن إعلان النسخة Offline مكتملة لأن قاعدة الأعمال وعمليات CRUD والتهيئة المحلية والتقارير والمحاسبة ليست مرتبطة بالكامل. يجب تنفيذ مراحل P0 وP1 وP2 قبل إصدار APK Offline نهائي للفحص.
