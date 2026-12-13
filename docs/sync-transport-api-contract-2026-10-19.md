# عقد SyncTransport الخادمي — 2026-10-19

## المسارات

جميع المسارات تبدأ بالبادئة العامة `/v1` وتتطلب `Authorization: Bearer <access-token>`.

### `POST /v1/sync/push`

يرسل دفعة من عمليات outbox. الحد الأقصى 100 عملية.

```json
{
  "deviceId": "device-...",
  "operations": [
    {
      "operationId": "op-1",
      "entityType": "admin_product",
      "entityId": "company-1:product-1",
      "operation": "upsert",
      "payload": {"id": "product-1"},
      "requestHash": "sha256:...",
      "version": 3
    }
  ]
}
```

يمنع الخادم إعادة استخدام `operationId` مع `requestHash` مختلف. العمليات المتكررة بنفس البصمة تعيد النتيجة السابقة دون تكرار الأثر.

### `GET /v1/sync/pull?deviceId=...&cursor=...&limit=100`

يعيد أحداث التغيير بعد cursor. `cursor` رقمي opaque بالنسبة للعميل، و`hasMore` يحدد وجود دفعة أخرى.

### `POST /v1/sync/resolve`

```json
{"conflictId":"op-1:4","resolution":"local"}
```

يسجل اختيار `local` أو `remote`. لا يطبق قرارًا محاسبيًا تلقائيًا؛ تطبيق القرار على domain ledger يحتاج adapter خاص بالمجال ومراجعة الصلاحيات.

## الجداول

- `sync_events`: سجل أحداث append-only مع sequence وversion.
- `sync_push_idempotency`: نتيجة كل عملية لكل مستخدم/جهاز.
- `sync_conflict_resolutions`: قرارات حل التعارض.

## ربط المجالات

`SyncDomainApplier` يقبل فقط العمليات التالية ويستدعي خدمات المجال الموجودة، ولا ينفذ SQL محاسبيًا مكررًا:

- `inventory_receipt` → `InventoryService.receive`.
- `inventory_adjustment` → `InventoryService.adjust`.
- `payment_receipt` → `AccountingService.recordReceipt`.
- `purchase_receipt` → `PurchaseOrderService.receive`.
- `supplier_payment` → `PurchaseOrderService.paySupplier`.

كل خدمة مجال تتحقق من `companyId` وصلاحية المستخدم، وتنفذ معاملتها وidempotency الخاص بها. بعد نجاحها فقط يُكتب حدث `sync_events`. إذا انقطع التنفيذ بعد نجاح المجال وقبل تسجيل الحدث، فإن إعادة العملية آمنة لأن خدمة المجال تعيد النتيجة من جدول idempotency بدل تكرار القيد أو حركة المخزون.

عمليات `entityType` غير المدرجة تُرفض ولا تُسجل كأنها نُفذت. و`pull` يعيد فقط أحداث المستخدم أو أحداث الشركات التي يملك المستخدم وصولًا إليها.

## ملاحظات أمان

- الحارس يتحقق من access token والمستخدم.
- لا تُقبل عملية مجال دون `companyId`؛ adapter المجال يستدعي خدمة المجال التي تتحقق من نطاق الشركة والصلاحية قبل قبول عملية business حساسة.
- لا يتم اعتبار القبض أو الدفع أو حركة المخزون مرحّلة بمجرد قبول حدث المزامنة؛ يجب ربطها بخدمة المجال داخل transaction.
- `SyncService` الحالي هو عقد/سجل أحداث قابل للربط المستقبلي، وليس مزود سحابيًا ولا طبقة تسوية نهائية لكل المجالات.
