# وحدة البحث — دمج وتشغيل واختبار

هذه جولة مصدر فقط. لا تنفيذ لأي flutter build web أو flutter build apk.

## الاستدعاء

```dart
import 'package:app/features/search/search.dart';
SearchField(topic: 'cash-customers', label: 'رقم الهاتف',
 controller: phone, valueOf: (hit) => hit.values['phone'] ?? '',
 onSelected: (hit) { selectedCustomerId = hit.id; });
```

`SearchSelect` للنماذج المرتبطة بمعرفات: يمنع تحويل نص حر إلى ID صحيح.
`SearchField` لاقتراح قيمة نصية مع إبقاء الإدخال اليدوي.
`SearchButton` يفتح البحث المستقل؛ النتيجة إما اختيار يعود للحقل، أو تفاصيل للقراءة وفتح الشاشة المختصة.

## المعمارية

قاعدة SQLite المحلية (وعلى الويب WASM فوق IndexedDB) ← سجل أنواع صريح ← read-through index بالتطبيع حسب إصدار السجل ← SearchService ← SearchField/SearchScreen.
التعديل أو الحذف يُقرأ في الاستعلام التالي، ولا توجد نسخة بيانات مالية ثانية.
المصدر المحلي هو الافتراضي، Debounce=300ms، سقف الصفحة 100.
تغيير المستخدم أو الشركة يعيد تهيئة المزود ويلغي النتائج المعلقة.
الجداول الحساسة والحقول الخام خارج الفهرس. العمليات المالية الأصلية لم تتغير.

## عقود API — كود واختبارات، لم تنشر على خادم إنتاج

`GET /v1/companies/:companyId/search`
`GET /v1/companies/:companyId/search/:topic`
`GET /v1/store/:companyId/search/products`
`GET /v1/store/:companyId/search/products/:id`
`GET /v1/store/:companyId/search/details`

المعاملات: `q, from=YYYY-MM-DD, to=YYYY-MM-DD, category=<ID>, limit=1..100, offset=0..10000`.
التاريخ UTC شامل اليوم الأخير. الأنواع بلا تواريخ (مثلاً بعض حسابات الخادم) لا تُعامل كأنها مؤرخة.
الاستجابة: `{ items:[{id,topic,title,subtitle,values,at}], total,limit,offset,source }`.

الأنواع: products, categories, customers, cash-customers, credit-customers, suppliers, orders, sales-invoices, purchases, receipts, accounts, banks, wallets, warehouses, journals, delivery, shipments, cost-centers, returns.
كل نوع يفحص صلاحيات مجاله والشركة على الخادم. الاستعلامات SQL بمعاملات مربوطة وأسماء جداول من سجل ثابت.
المتجر العام يعرض المنتجات النشطة وتفاصيلها المصادق عليها فقط، ولا دليل عملاء أو حسابات.
طلبات البحث ليست بروتوكول مزامنة ولا تُكتب نتائجها آلياً كقيود أو نسخ سلطوية محلية.

## نطاق الدمج الحالي

السلة (اسم العميل النقدي وهاتفه)، اسم الدافع في سند القبض، أسماء ورموز البنوك والمحافظ، أسماء/SKU المنتجات في محرري الكتالوج، المورد والمخزن والصنف في فاتورة المشتريات، والعميل في المبيعات اليدوية.
لا ندعي استبدال كل TextField حرفياً: كلمات المرور وOTP والروابط والمبالغ والكميات تبقى حقولاً بضوابطها الأصلية. النماذج المستقبلية تستخدم المكون المصدّر دون نسخ المنطق.

## إصلاح v23 دون إعادة بناء

`node scripts/prepare-web-release.mjs --web-dir /path/to/existing/build/web`

يغيّر index/bootstrap/worker فقط. يثبت معرّف الإصدار على SHA256 للتطبيق الموجود، ويحمّل CanvasKit محلياً من الموقع بدلاً من CDN.
عامل الخدمة السابق يُحال للتقاعد عبر مساره نفسه، وتُزال caches الخاصة بأصول Flutter فقط.
لا indexedDB.deleteDatabase ولا localStorage.clear. لا إعادة تحميل لا نهائية ولا رسائل تطلب مسح بيانات المستخدم.
تم فحص fresh desktop وmobile emulation وإعادة تحميل عادية، وحالة كاش قديم مُحاكاة مع حفظ localStorage وIndexedDB وbusiness-cache.
الإبقاء على نسخة الموقع: https://alaber-v23.surge.sh/
هذه v23 القديمة المصححة في التحميل فقط؛ البحث الجديد ينتظر أمر بناء لاحق.

## تقدير الجهد المرجعي

4–6 أيام عمل هندسية لمطور متمرس لنطاق مشابه، و1–2 يوم قبول يدوي متعدد الأجهزة. هذه ليست مدة الجلسة ولا وعداً ببناء أو نشر جديد.
اختبارات Widget ووحدات وخادم HTTP محلية تمت الآن، أما قبول جهاز فعلي وبناء إصدار يحتوي البحث فمؤجلان بطلب المستخدم.
