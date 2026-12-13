# مصفوفة المزامنة Offline — AlABER

**المرجع:** `main@bde960e`
**الحالة:** baseline فجوات؛ الصف لا يعد مكتملًا إلا إذا اكتملت كل الأعمدة واختباره.

## ضمانات النقل العامة الحالية

`LocalDatabase.putAndQueueAtomic` يثبت معاملة SQLite واحدة بين `entity_records` و`sync_operations`. توجد request hash وoperation id وretry/lease/dead-letter وconflicts، ويعاد `sending` إلى `pending` عند فتح القاعدة إذا انتهت lease. لكن الإعداد Offline غير محفوظ، ولا توجد مصفوفة UI كاملة أو connectivity/lifecycle integration موثقة.

## التطابق

| العملية المحلية | mutation محلية حالية | نوع Outbox | adapter الخادم | remote event/result | pull إلى SQLite | تحديث UI | الحالة |
|---|---|---|---|---|---|---|---|
| إنشاء/تعديل تصنيف | `entity_records(admin_category)` | `admin_category` | `CatalogAdminService.createCategory` | category response | غير موثق | غير مكتمل | جزئي |
| إنشاء/تعديل منتج | `entity_records(admin_product)` | `admin_product` | create/update فقط | product response | غير موثق | provider جزئي | جزئي |
| استلام مخزون | pending/entity عام | `inventory_receipt` | `InventoryService.receive` | movement/balance | غير موثق | غير مكتمل | جزئي |
| تعديل مخزون | pending/entity عام | `inventory_adjustment` | `InventoryService.adjust` | movement/balance | غير موثق | غير مكتمل | جزئي |
| قبض عميل | `payment_receipt` projection | `receipt`/`payment_receipt` | `AccountingService.recordReceipt` | receipt/journal | غير موثق | غير مكتمل | جزئي |
| حساب بنكي | bank projection | `bank_account` | create/set-active فقط | bank response | غير موثق | محدود | جزئي |
| مركز تكلفة | center projection | `cost_center` | `CostCenterService.create` | center response | غير موثق | محدود | جزئي |
| شراء/استلام/مرتجع | pending فقط لبعض العمليات | `purchase_operation`/`purchase_receipt` | `PurchaseOrderService` | order/receipt/return | غير موثق | غير مكتمل | جزئي |
| دفع مورد | pending فقط | `supplier_payment` | `paySupplier` | payment/journal | غير موثق | غير مكتمل | جزئي |
| سطر سلة | `entity_records(cart_line)` | `cart_line` | `CommerceSyncApplier` | cart response | غير موثق | محدود | **عقد يحتاج قبولًا** |
| طلب/Checkout | `entity_records(order)` | `order` | `CommerceSyncApplier` | order/invoice | غير موثق | غير مكتمل | **P0** |
| رسالة Connect | pending message | `assistant_message` | `AlaberConnectService.chat` | message response | لا؛ Online-only | لا | Online-only |
| إعداد Connect | config projection محتمل | `connect_config` | Connect service | config response | غير موثق | محدود | Online-only |
| تقرير مالي | cache/report projection | لا | reports API | report payload | لا؛ cache فقط | يعرض آخر cache | **ليس Offline report** |

## أنواع الخادم المثبتة

`SyncDomainApplier` الحالي يعالج: `address`, `cart_line`, `order`, `inventory_receipt`, `inventory_adjustment`, `payment_receipt`, `receipt`, `supplier_payment`, `purchase_receipt`, `purchase_operation`, `bank_account`, `admin_category`, `admin_product`, `cost_center`, `cost_assignment`, `cost_access`, `connect_config`, `assistant_message`. أي نوع آخر يجب منعه محلياً أو إضافة adapter وعقد واختبار قبل استخدامه.

## شروط الإغلاق

- companyId وdeviceId وactorId في كل operation، والتحقق من العضوية قبل push/pull.
- transaction واحدة للـdomain mutation وsync event على الخادم؛ retry idempotent لا يكرر القيد أو المخزون.
- pull cursor دائم، تطبيق version/conflict policy، وعزل الشركات باختبارات عدائية.
- trigger عند startup/resume/connectivity/manual، مع عدم إنشاء Dio request في Offline.
- لكل صف اختبار repository + contract + replay/idempotency + UI refresh.

## قرار المزامنة

المزامنة الحالية **جزئية وغير صالحة لشهادة الإغلاق**. يمنع عرض `order` أو `cart_line` كعملية تجارية رسمية Offline حتى يعتمد عقدها واختبارات تكرارها، ويمنع اعتبار التقارير المحلية مكتملة لأنها cache.
