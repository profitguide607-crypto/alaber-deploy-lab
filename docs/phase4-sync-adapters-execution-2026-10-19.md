# تقرير تنفيذ المرحلة الرابعة — Sync Adapters

## النطاق

إغلاق الفجوة بين أنواع العمليات التي ينشئها Flutter في SQLite outbox وبين الحالات التي يستطيع الخادم إعادة تشغيلها بأمان.

## ما تم تنفيذه

- `bank_account` → `BankAccountsService.create/setActive`.
- `admin_category` → `CatalogAdminService.createCategory`.
- `admin_product` → `CatalogAdminService.createProduct/updateProduct`، مع دعم معرفات deterministic للمنتج والـvariants.
- `connect_config` → `AlaberConnectService.saveStore/saveKnowledge`.
- `assistant_message` → `AlaberConnectService.chat`.
- `cost_center` → `CostCenterService.create`.
- `cost_assignment` → `CostCenterService.assignWarehouse`.
- `cost_access` → `CostCenterService.grantAccess/revokeAccess`.

كما تم:

- تصدير `CatalogAdminService` و`AlaberConnectService` من الوحدات.
- ربط `CatalogModule` و`AlaberConnectModule` داخل `SyncModule`.
- تحويل `SyncDomainApplier.apply` إلى async.
- تحويل `SyncService.push` إلى async وانتظار التطبيق قبل تسجيل event.
- منع تخزين WhatsApp access token في outbox أثناء offline.
- إضافة تحقق payload للأنواع الجديدة، company scope، permission scope، operation names، integers، booleans، lines، وenum values.

## نتائج التحقق

- Server build: ناجح.
- Server lint: ناجح.
- Server tests: **114/114 ناجحة**.
- Flutter analyze: ناجح بلا أخطاء مانعة.
- Flutter tests: **43/43 ناجحة**.
- Flutter Web release build: ناجح.
- Contract scan: كل أنواع outbox المستخدمة في Flutter لها case خادمي، والنتيجة `missing=[]`.
- Line-limit check: ناجح؛ لا ملف يتجاوز 500 سطر.
- `git diff --check`: ناجح.

## ملاحظة إطلاق مهمة

تم إغلاق فجوة implementation على مستوى الكود، لكن إثبات 10/10 إنتاجياً يتطلب تشغيل staging حقيقي لكل adapter عبر `/sync/push`، مع اختبارات:

1. replay وduplicate بنفس `operationId`.
2. request hash مختلف لنفس operation ID.
3. crash/failure بين domain mutation وتسجيل sync event.
4. cross-company authorization denial.
5. WhatsApp secret non-persistence.
6. assistant/network timeout behaviour.

لذلك التقييم التنفيذي الحالي **9.6/10**، ويصبح 10/10 فقط بعد حفظ أدلة E2E/staging لهذه السيناريوهات.
