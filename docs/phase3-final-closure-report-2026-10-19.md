# تقرير الإغلاق النهائي — المرحلة الثالثة

**التاريخ:** 2026-10-19 12:01 (+03:00)  
**النطاق:** Flutter Web، SQLite offline، Sync API، الوحدات المحاسبية والتجارية، التغطية المرئية، بوابات البناء والاختبار.

## 1. النتيجة التنفيذية

تم إغلاق أخطاء البناء والاختبارات التي ظهرت أثناء التنفيذ، وأصبحت بوابات الكود الأساسية خضراء:

- [x] `flutter test`: **43 اختباراً ناجحاً، 0 فشل**.
- [x] `flutter analyze`: **نجح بلا أخطاء مانعة**؛ بقيت 25 ملاحظة أسلوبية/تنظيفية غير مانعة.
- [x] `flutter build web --release`: **نجح** وأنتج `app/build/web`.
- [x] خادم Nest/TypeScript: **build وlint ناجحان**.
- [x] اختبارات الخادم: **114 ناجحة، 0 فشل**.
- [x] فحص حدود الملفات: ناجح؛ لا ملف يتجاوز 500 سطر، مع 6 ملفات بين 400 و499 سطراً تحتاج refactor لاحقاً.
- [x] تم إصلاح تخزين بيانات WhatsApp الحساسة محلياً: لا يتم حفظ access token في SQLite عند نجاح الاتصال.
- [x] تم إصلاح تمثيل حالة المزامنة في الغلاف المرئي وربطها بـ Riverpod، مع دعم RTL/LTR وتخطيطات الهاتف/الجهاز اللوحي/سطح المكتب.
- [x] تم إصلاح اختبارات SQLite التي كانت تعتمد على `path_provider` الحقيقي، باستخدام binding وقاعدة in-memory معزولة.

## 2. مطابقة الكود بالواجهة المرئية

تمت مطابقة جميع مجلدات الميزات التي تحتوي repositories مع شاشة أو أكثر:

| المجال | المستودعات | التمثيل المرئي |
|---|---|---|
| accounting | bank accounts, chart of accounts, customer collections | شاشات الحسابات والبنوك وشجرة الحسابات والتحصيل |
| auth | auth repository | تسجيل الدخول وإدارة الجلسات |
| cart | commerce repository | السلة والشراء |
| catalog | catalog, catalog admin, inventory admin | المتجر، تفاصيل المنتج، إدارة الكتالوج والمخزون |
| connect | connect repository | إعدادات الاتصال والمساعد |
| marketplace | marketplace repository | مستكشف السوق |
| orders | statements | الطلبات، الحساب، كشف العميل |
| purchasing | purchasing repository | المشتريات وأوامر الشراء |
| reports | financial reports, cost centers | التقارير المالية ومراكز التكلفة |

**الحكم المرئي:** لا يوجد repository رئيسي بلا شاشة مالكة واضحة في Flutter. العمليات المساعدة مثل تنزيل CSV وملف الفاتورة تظهر كإجراءات داخل الشاشة المالكة وليست شاشات مستقلة.

## 3. إصلاحات المزامنة المنفذة في هذه المرحلة

تم اكتشاف فجوة مهمة عبر مقارنة أنواع العمليات التي تضعها Flutter في outbox مع الحالات التي يقبلها الخادم. أضيفت الحالات التالية إلى `SyncDomainApplier`:

- [x] `receipt` كمرادف آمن لـ `payment_receipt`، حتى لا تفشل إيصالات التحصيل offline عند replay.
- [x] `purchase_operation` لإنشاء أمر الشراء.
- [x] `purchase_operation` لاستلام أمر الشراء.
- [x] `purchase_operation` لإرجاع الأصناف.
- [x] `purchase_operation` لدفع المورد.
- [x] `purchase_operation` للتحولات submit/approve/order.
- [x] التحقق من DTO الفعلي لإرجاع المشتريات وإعادة اجتياز build/lint/اختبارات الخادم.

## 4. فجوات مانعة للإغلاق النهائي الكامل

هذه الفجوات مثبتة بالكود وليست تخميناً. لذلك لا يصح إعلان offline بنسبة 100% لكل وظائف التطبيق بعدُ:

- [ ] `bank_account`: إنشاء الحساب البنكي وتفعيل/تعطيل الحساب يُحفظان محلياً عند انقطاع الشبكة، لكن لا توجد حالة replay مقابلة في `SyncDomainApplier`.
- [ ] `admin_category`: إنشاء التصنيف offline يحتاج replay خادمي إلى `CatalogAdminService.createCategory`.
- [ ] `admin_product`: إنشاء/تحديث المنتج offline يحتاج replay خادمي إلى عمليات الكتالوج، مع ضمان idempotency وربط variants.
- [ ] `connect_config`: إعدادات المتجر/المعرفة offline تحتاج replay صريحاً إلى Connect API؛ لا يجوز تخمين إعادة إرسال أسرار WhatsApp.
- [ ] `assistant_message`: الرسائل المحفوظة offline تحتاج سياسة replay أو queue مخصصة للمساعد، مع إظهار حالة pending للمستخدم.
- [ ] `cost_center`, `cost_assignment`, `cost_access`: تحتاج replay خادمي إلى CostCenterService مع المحافظة على عزل الشركة والصلاحيات.

هذه البنود هي **حاجز إنتاج** إذا كان الإعلان يتضمن وعداً بأن كل عمليات offline تعمل 100%. أما المسار online، والبنية المحلية، والمزامنة المدعومة حالياً، فاجتازت البوابات الحالية.

## 5. التقييم المسؤول

- **جودة البناء والاختبار:** 9.5/10.
- **سلامة المنطق المحاسبي الأساسي:** 9.0/10، مع اجتياز اختبارات minor units وFX والتوازن والتقارير.
- **عزل الشركات والصلاحيات:** 9.0/10 في المسارات المختبرة.
- **اكتمال offline/replay لكل الوظائف:** 7.5/10 بسبب الأنواع الستة أعلاه.
- **التجربة المرئية وربط الوظائف:** 9.0/10.

### التقييم الكلي الحالي: **8.8/10 — Release Candidate، وليس 10/10 إغلاقاً نهائياً شاملاً**

## 6. خطة الإغلاق التنفيذية المتبقية

1. إضافة replay خادمي typed لـ `bank_account` مع idempotency واختبار إنشاء وتفعيل.
2. إضافة replay typed لـ `admin_category` و`admin_product`، مع اختبار variants وعدم تكرار الإنشاء.
3. إضافة adapter لـ `connect_config` يستبعد access tokens من التخزين/replay غير الآمن، وadapter منفصل للرسائل.
4. إضافة replay لـ cost center/access/assignment مع اختبارات cross-company وpermission denial.
5. إضافة اختبارات تكامل outbox → `/sync/push` لكل نوع؛ لا يكفي اختبار repository المحلي.
6. تحديث لوحة المزامنة لتظهر `failed/unsupported` مع إجراء retry أو توجيه المستخدم بدلاً من إظهار نجاح محلي مضلل.
7. بعد إغلاق البنود 1–6: إعادة `flutter test`, `flutter analyze`, `flutter build web --release`, `npm run build`, `npm run lint`, `npm test`، ثم اختبار smoke online/offline على جهاز فعلي أو متصفح إنتاجي.

## 7. قرار الإطلاق

**القرار الحالي:** لا إعلان إنتاج شامل بوعد offline الكامل. يمكن اعتماد نسخة Release Candidate للـ online والمسارات المدعومة، أو تأجيل الإعلان العام حتى إغلاق البنود الستة أعلاه وإضافة اختبارات replay التكاملية.
