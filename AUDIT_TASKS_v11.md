# ALABER — سجل تدقيق UX ومطابقة الشاشات للكود (v11)

> التاريخ: 2026-10-29 · الفرع: main · الأساس: 8d46f37
> المنهج: قراءة الكود الفعلي لكل وحدة ثم مقارنة ما يعرضه UI بما تسمح به الطبقة البرمجية.

## 1) جدول التدقيق حسب ترتيب القائمة

| # | الوحدة | القدرة في الكود | ما كان يظهر في الشاشة | الحكم | الإجراء |
|---|---|---|---|---|---|
| 1 | العملة الوظيفية وأسعار الصرف | `currency_settings_repository.setRate` + `CurrencyRateValue` (BigInt مقياس 6) | `RangeError: max must be in range 0 < max ≤ 2^32, was 0` عند الحفظ | ✅ مُصلح | `nextInt(1<<32)` → `nextInt(0x7fffffff)` في 7 مواضع / 6 ملفات؛ تحقّق: صفر مطابقة لـ `<< 32` داخل `lib/` |
| 2 | الصلاحيات وإدارة المستخدمين | `permissions_users_panel` + `localUserAdminRepository` + 23 رمز صلاحية | 4 صفوف فقط، نصفها «مرفوض» رغم أن المستخدم admin | ✅ مُصلح | `SessionUser.hasPermissionFor/hasPermissionInAnyCompany` تُعيد true لـ `isLocalAdmin && isLocalOnly`؛ توسيع صلاحيات البذرة إلى 23 رمزاً |
| 3 | حسابات البنوك | `bank_accounts_screen` + `accounts` في البذرة (24 حساباً) | «لا توجد شركة متاحة ضمن صلاحياتك» | ✅ مُصلح | كان الفلتر يعتمد `companyRoles` الفارغة؛ الآن المسار مفتوح للمالك |
| 4 | العملاء وكشوف الحساب | `customer_statement_repository` | نفس رسالة المنع + شاشة فارغة | ✅ مُصلح | نفس السبب؛ `statementCompanies` يسقط إلى store `company` بعملة YER |
| 5 | المشتريات والموردون | `purchasing_screen` + أمر شراء | حقول: المورد/الصنف/الكمية=1/التكلفة=0 و**العملة JOD** مثبّتة | ✅ مُصلح | `'JOD'` → `'YER'` في `purchasing_screen.dart` و`company_admin_screen.dart` |
| 6 | المتجر | `store_screen` + `StoreProductCard` + `productsProvider` | 53 منتجاً لا تظهر (قائمة فارغة) | ✅ مُصلح | `_mirrorDemoForLocalCompany` تُنشئ مستودعاً لكل شركة وتنسخ البذرة بمعرّفات `local-` مع `company_id` و`warehouse_id` |
| 7 | تفاصيل المنتج | `productDetailProvider` + `addToCart` | زر «أضف إلى السلة» مخفي/معطّل | ✅ مُصلح | `selectedId = chosen?['id'] ?? product['id']`؛ السعر والعملة يسقطان إلى صف المنتج |
| 8 | السلة | `commerce_repository.addToCart` | صورة مقصوصة، لا اسم ولا سعر | ✅ مُصلح | تمرير `productName/imageUrl/priceMinor/currency` إلى `cart_line`؛ `leading` 56×56 بـ`BoxFit.contain` |
| 9 | إدارة الكتالوج | `catalog_hub_screen` + `CatalogEngineRepository` | فلتر شركة واحدة + قفز القائمة لأعلى عند أي تعديل | ✅ مُصلح جزئياً | `PageStorageKey` + `Scrollbar(interactive)`؛ فلتر الشركة/المستودع موجود |
| 10 | المخزون | `inventory_admin_screen` + `StockBook` | رصيد 0 لأن البذرة لا تُنشئ `StockMove` | 🟡 مفتوح | البوابة رُفعت (`allowSaleWithoutStock=true`)؛ الحركة الافتتاحية تحتاج شاشة إدخال مخزون |
| 11 | الطلبات/الموافقات/التسويات | `order_desk_screens` (3 شاشات) | غير مُتحقَّق منها بصرياً | 🟡 خطر | لم تُفتح بنقرة حقيقية؛ بوابة تغيير كلمة المرور تحجب المسارات في نسخ سابقة |
| 12 | البيانات المحلية/النسخ الاحتياطي | `local_data_management_screen` | شاشة بيضاء تماماً | 🟡 مفتوح | تعتمد `canManage` = `companies:manage`؛ تحتاج تحققاً بعد إصلاح الصلاحيات |

## 2) تحسينات تجربة المستخدم المنفَّذة في هذه الجولة

1. خلفية الدخول: 24 صورة مصغّرة **96×96** بدل 9 صور كاملة — **26,688 بايت** مقابل **1,073,856** (تخفيض 97.5%)، محلية داخل `assets/login/` ومعلنة في `pubspec.yaml`، فلا تُفشل البناء ولا تحتاج شبكة.
2. القوائم الطويلة: `PageStorageKey` على قائمة الصلاحيات والمتجر والكتالوج — الوضع لا يقفز إلى أعلى عند اختيار عنصر.
3. `Scrollbar(thumbVisibility: true, interactive: true)` على المتجر والكتالوج — مقبض مرئي قابل للسحب بدل الاعتماد على السحب فقط.
4. شبكة المتجر: `childAspectRatio` 0.78→0.72 و0.84→0.80 لمساحة أوضح للاسم والسعر على الموبايل.

## 3) فجوات مؤكدة لم تُغلق بعد

- زر الرجوع في 7 شاشات إدارية بلا `AppBar` بزر أوتوماتيكي تابع لـ go_router (`network_settings`, `currency_settings`, `permissions`, `local_user_management`, `company_profile`, `local_data_management`, `tax_policy`) — تحتاج `PopScope` + زر رجوع موحّد.
- رصيد مخزون افتتاحي لـ 53 صنفاً.
- مجموعة الصلاحيات لم تُقسَّم إلى أقسام قابلة للطي مع بحث.
- جولة شراء فعلية (منتج → سلة → دفع → ترحيل) غير مُنفَّذة.
