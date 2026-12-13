# نموذج البيانات Offline — AlABER

**الحالة:** وثيقة تصميم وقياس فجوة، وليست ادعاء تنفيذ.
**المرجع:** `main@c293e09`.

## قاعدة المصدر الحالية

قاعدة Flutter الحالية تنشئ جداول النقل والإعدادات العامة: `cache_entries`, `sync_metadata`, `app_settings`, `sync_operations`, `sync_conflicts`, `entity_records`. أضيف `app_settings` لحفظ سياسة `hybrid/offline/onlineOnly` وعنوان API وخيار Wi‑Fi فقط، لكنه ليس بديلاً عن migrations أعمال versioned أو foreign keys. `entity_records.payload_json` يصلح projection مؤقتاً، لكنه لا يحقق سلامة العلاقات أو التقارير أو القيود المحاسبية.

## النموذج المطلوب قبل الإغلاق

كل جدول أدناه يجب أن يضاف عبر migration رقمية غير هادمة، مع `company_id` حيث ينطبق، ومفاتيح أجنبية وفهارس واختبارات ترقية واستعادة.

| المجال | الجداول المطلوبة | مفاتيح/قيود أساسية | الحالة الحالية |
|---|---|---|---|
| الهوية | `users`, `local_auth_credentials`, `companies`, `user_company_roles`, `permissions`, `app_settings`, `audit_log` | hash محلي آمن، عضوية شركة، إعداد offline افتراضي | غير موجود |
| الأساس | `branches`, `currencies`, `exchange_rates` | company scope، minor units، unique code | غير موجود |
| الحسابات | `accounts`, `journal_entries`, `journal_lines`, `accounting_periods` | توازن debit=credit، منع حذف المرحل، FK مركبة | غير موجود |
| النقد والبنوك | `bank_accounts`, `cash_accounts`, `receipts`, `payments` | ارتباط بالحساب والقيد والشركة | projection عام فقط |
| الأطراف | `customers`, `suppliers`, `addresses` | company scope، منع cross-company | projection عام/غير مكتمل |
| الكتالوج | `categories`, `brands`, `units`, `products`, `product_variants`, `prices` | SKU/slug داخل الشركة، FK category/unit | projection عام |
| المخزون | `warehouses`, `inventory_balances`, `inventory_movements`, `inventory_lots` | `(company_id, warehouse_id)`، أثر الحركة ذري | غير موجود كدفتر محلي |
| المشتريات | `purchase_orders`, `purchase_lines`, `purchase_receipts`, `purchase_returns`, `supplier_payments` | حالة الطلب، أثر الاستلام، FK مركبة | projection + pending |
| المبيعات | `carts`, `cart_lines`, `orders`, `order_lines`, `invoices`, `invoice_lines`, `sales_returns` | totals بالم minor units، حالات انتقال مضبوطة | projection + pending |
| الشحن/الدفع | `shipments`, `shipment_events`, `payment_intents` | Connectors الخارجية Online-only إن لم يوجد عقد | غير مكتمل |
| النقل | `sync_operations`, `sync_metadata`, `sync_conflicts`, `sync_dead_letters` | operation hash، lease، retry، company/device/actor | جزئي موجود |

## متطلبات كل migration

1. رقم وترتيب ثابتان ومصدر manifest واحد.
2. `PRAGMA foreign_keys=ON` واختبار FK فعلي.
3. migration جديدة forward-only؛ لا تعديل صامت لقاعدة مستخدم.
4. اختبار فتح قاعدة فارغة، ترقية قاعدة من كل إصدار مدعوم، وrestore مع checksum.
5. عزل الشركة في schema لا في JSON فقط.
6. معاملة ذرية للكتابة المحلية وOutbox.
7. عدم إدخال seed تجريبي للمنتجات أو العملاء أو الفواتير.

## القواعد المحاسبية

- تخزين المبالغ بوحدات صغرى صحيحة أو Decimal contract ثابت، ومنع floating point.
- لا يحفظ `journal_entry` قبل تحقق تساوي المدين والدائن.
- القيد المرحل لا يحذف؛ يصحح بعكس محاسبي.
- الضرائب لا تخمن: يلزم tax code/rate/effective date وسياسة تقريب معتمدة.
- كل تقرير محلي يجب أن يقرأ ledger محلياً، لا آخر response محفوظ فقط.

## قرار الوثيقة

النموذج الحالي **غير كافٍ للإغلاق**. هذه الوثيقة هي baseline للتنفيذ اللاحق وليست شهادة اكتمال.
