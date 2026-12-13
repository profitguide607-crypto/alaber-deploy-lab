# 19 — مصفوفة تصنيف المسارات (T-2-01)
## إغلاق GAP-5 · من وثيقة `.md` إلى سياسة قابلة للاختبار

> **الوضع قبل:** التصنيف موجود في `docs/OFFLINE-COVERAGE-MATRIX.md` بكلمة «جزئي» في 22 صفاً، ولا شيء يمنع انحرافه.
> **الوضع بعد:** كل مسار له قرار ثنائي (`offlineCapable` / `explicitlyOnline`) في الكود، واختبار يفشل عند إضافة مسار بلا تصنيف.

---

## 1. الجرد الفعلي: 34 مساراً في `app/lib`

استُخرجت المسارات من `path: '...'` في كود التطبيق. النتيجة: **34 مساراً** = 22 مسار أعمال + 12 مسار بنية تحتية.

---

## 2. مسارات الأعمال (22) — القرار والمسوّغ

| # | المسار | القرار | المسوّغ الفني | ما يجب أن يعمل بلا شبكة | المرحلة |
|---:|---|---|---|---|---|
| 1 | `/catalog` | `offlineCapable` | القراءة من cache محلي مسموح بها | قائمة الأصناف + الأسعار المحفوظة + بحث محلي | PH-2 |
| 2 | `/categories` | `offlineCapable` | بيانات مرجعية شبه ثابتة | قائمة الفئات | PH-2 |
| 3 | `/product/:slug` | `offlineCapable` | يعتمد على cache الكتالوج | تفاصيل صنف + توفّر محفوظ | PH-2 |
| 4 | `/cart` | `offlineCapable` | سلة محلية أصلها الجهاز | إضافة/حذف/تعديل + حساب محلي | PH-2 |
| 5 | `/orders` | `offlineCapable` | الطلبات تُنشأ محلياً وتُزامَن | قائمة + حالات + معلّق | PH-2 |
| 6 | `/orders/:orderId` | `offlineCapable` | تفاصيل من السجل المحلي | عرض + حالة مزامنة | PH-2 |
| 7 | `/notifications` | `offlineCapable` | تُقرأ من `lf_notifications` | قائمة + حالة مقروء | PH-2 |
| 8 | `/admin/catalog` | `offlineCapable` | إدارة أصناف/أسعار بلا شبكة مطلوبة | CRUD + outbox | PH-2 |
| 9 | `/admin/customers` | `offlineCapable` | عملاء + تحصيل | CRUD + كشف حساب محفوظ | PH-2 |
| 10 | `/admin/collections` | `offlineCapable` | تحصيل نقدي يحدث في المتجر | إنشاء إيصال + outbox | PH-2 |
| 11 | `/admin/inventory` | `offlineCapable` | جرد/تسوية على أرض الواقع | حركة مخزون + outbox | PH-2 |
| 12 | `/admin/purchasing` | `offlineCapable` | أوامر شراء تُنشأ عند المورد | إنشاء أمر + outbox | PH-3 |
| 13 | `/admin/purchasing/invoice/:orderId` | `offlineCapable` | عرض/طباعة من المحلي | عرض + PDF من بيانات محلية | PH-3 |
| 14 | `/admin/manual-sales` | `offlineCapable` | بيع يدوي (POS) — أهم مسار بلا شبكة | فاتورة + قيد + طباعة | PH-2 |
| 15 | `/admin/accounts` | `offlineCapable` | دليل الحسابات مرجعي | عرض + إنشاء حساب | PH-3 |
| 16 | `/admin/cost-centers` | `offlineCapable` | مراكز تكلفة مرجعية | CRUD | PH-3 |
| 17 | `/admin/banks` | `offlineCapable` | إعداد حسابات بنكية | CRUD + ربط محاسبي | PH-3 |
| 18 | `/admin/tax-policy` | `offlineCapable` | سياسة ضريبية بنسخ — تُقرأ محلياً | عرض النسخة الفعّالة + تثبيتها | PH-2 |
| 19 | `/admin/currencies` | `offlineCapable` | أسعار صرف محفوظة | عرض + تثبيت سعر تشغيلي | PH-3 |
| 20 | `/admin/reports` | **`explicitlyOnline`** | التقارير المالية تحتاج مصدر الحقيقة الكامل؛ عرض cache فقط مضلّل | ❌ لا يُدّعى offline — تظهر حالة «تحتاج اتصالاً» صريحة | PH-4 |
| 21 | `/admin/marketplace` | **`explicitlyOnline`** | عروض مصادر خارجية بطبيعتها | ❌ لا تصفّح بلا شبكة | PH-6 |
| 22 | `/admin/connect` | **`explicitlyOnline`** | محادثة/مساعد خارجي + قرار fail-closed | ❌ لا يعمل بلا شبكة | PH-6 |

**النتيجة: 19 مساراً `offlineCapable` + 3 مسارات `explicitlyOnline`.** صفر «جزئي».

---

## 3. مسارات البنية التحتية (12) — قرارها من نوع آخر

| # | المسار | القرار | السبب |
|---:|---|---|---|
| 1 | `/` | `explicitlyOnline` | توجيه أولي يعتمد على جلسة الخادم |
| 2 | `/sign-in` | `explicitlyOnline` | المصادقة تحتاج الخادم (لا تسجيل دخول بلا شبكة بالتصميم) |
| 3 | `/loading` | `infrastructure` | ليست وظيفة أعمال |
| 4 | `/change-password` | `explicitlyOnline` | عملية حساسة على الخادم |
| 5 | `/account` | `offlineCapable` | يعرض بيانات الجلسة المحفوظة |
| 6 | `/account/sessions` | `explicitlyOnline` | قائمة جلسات الخادم |
| 7 | `/account/permissions` | `offlineCapable` | الصلاحيات مخزّنة محلياً للفحص fail-closed |
| 8 | `/account/network-settings` | `infrastructure` | إعداد محلي بحت |
| 9 | `/admin/companies` | `offlineCapable` | مساحات العمل المحلية |
| 10 | `/admin/company-profile` | `offlineCapable` | بيانات شركة محفوظة |
| 11 | `/admin/local-data` | `infrastructure` | إدارة البيانات المحلية نفسها |
| 12 | `/admin/users` | `explicitlyOnline` | إدارة مستخدمين تحتاج الخادم |

**الإجمالي النهائي (مُطابق حرفياً لملف الكود `20`): 23 `offlineCapable` (19 أعمال + 4 حساب/شركات) + 8 `explicitlyOnline` (3 أعمال + 5 بنية) + 3 `infrastructure` = 34.**

---

## 4. الحصيلة قبل/بعد (بنفس مقياس المشروع)

| الحالة | قبل | بعد |
|---|---:|---:|
| «جزئي» | **22** | **0** |
| `offlineCapable` | 0 | **23** |
| `explicitlyOnline` | 0 | **8** |
| `infrastructure` | 0 | **3** |
| قابل للاختبار آلياً | لا | نعم (`local_first_policy_test.dart`) |

---

## 5. معيار القبول الثنائي (T-2-01)

```text
[ ] local_first_policy.dart يحتوي 34 مساراً مصنّفاً
[ ] اختبار: كل مسار فعلي في app_router له تصنيف → PASS
[ ] اختبار: مسار جديد بلا تصنيف يُفشل الاختبار (يُثبت بمسار وهمي)
[ ] اختبار: كل مسار offlineCapable له وحدة تخزين محلية مُسجَّلة
[ ] صفر كلمة "جزئي" في OFFLINE-COVERAGE-MATRIX.md (تُستبدل بالمرجع للسياسة)
[ ] OFFLINE-COVERAGE-MATRIX.md يشير إلى local_first_policy.dart كمصدر الحقيقة
```

**الدليل المطلوب `EV-2-01`:** مخرَج `flutter test test/core/local_first/local_first_policy_test.dart` بعدد حالات ≥5، وفيه اختبار الانحراف.

---

## 6. قرار إلزامي مرتبط (ADR-007)

ثلاثة مسارات `explicitlyOnline` **يجب أن تعرض حالة صريحة للمستخدم** لا خطأ شبكة عاماً:

| المسار | نص الحالة المقترح (عربي) |
|---|---|
| `/admin/reports` | «التقارير المالية تحتاج اتصالاً. آخر تحديث: {وقت}» |
| `/admin/marketplace` | «تصفّح السوق يحتاج اتصالاً.» |
| `/admin/connect` | «المحادثة والمساعد يحتاجان اتصالاً.» |

**المسوّغ:** المستخدم في وضع الطيران لا يجب أن يرى «خطأ غير معروف»؛ يجب أن يفهم أن هذا المسار **بطبيعته** يحتاج شبكة. هذا فرق بين منتج محترف ومنتج يعتذر.
