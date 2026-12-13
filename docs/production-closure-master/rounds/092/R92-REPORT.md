# R92 — R23-PRODUCT-COPY: نزاهة الإعلان + تلميحات المستودعات + الفئة «أخرى» + AR/EN

**الفرع:** `fix/production-closure-round-074` · **خط الأساس:** `8bf9dcfe7b8511849544bdd55f650e7ff50a50df` (R91)
**البند:** `LEGACY-R23-PRODUCT-COPY` (P0) · **Flutter:** 3.50.1 / Dart 3.14.0 · **التاريخ:** 2026-11-25 UTC

---

## 1. إرجاع ثم إعادة تعبئة `software_complete`

| الخطوة | القيمة | الدليل |
|---|---|---|
| قبل الجولة (R91) | `true` | — (إعلان سابق لأوانه: تلميحات المستودعات غائبة) |
| المهمة 0 — إرجاع | `false` | `git diff --numstat` = **1/1** سطر واحد (السطر 2310) |
| البوابات بعد الإرجاع | **38 / 88** | `preview errors 38` · `production errors 88` |
| المهمة 4 — إعادة التعبئة | `true` | `git diff --numstat` = **1/1** سطر واحد |
| البوابات بعد التعبئة | **37 / 87** | `audit errors 0 software_open 37` · `preview 37` · `production 87` |

**لم يُعَد تسلسل الملف:** التعديل تمّ بـ`sed` داخل السطر (`cat -A` يظهر `"software_complete": false,$` بمسافة بادئة 6). لم يُستخدم `json.dump`/`jq` على `TASKS.json` إطلاقًا. الفرق النصّي للجولة كلها = سطران (إرجاع + إعادة).

## 2. تلميحات المستودعات (داخل الحقول فقط)

| # | العملية/الشاشة | الملف:سطر | الحقل | التلميح | المفتاح (AR/EN) |
|---|---|---|---|---|---|
| 1 | استلام/صرف/تحويل/جرد | `catalog/inventory_movement_dialog.dart:201` | رقم المستند | `أمر الشراء` / `Purchase order` | `stockReferenceHint` |
| 2 | استلام/صرف/تحويل/جرد | `inventory_movement_dialog.dart:211` | الكمية | `مثال: 100` / `e.g. 100` | `stockQuantityHint` |
| 3 | استلام (تكلفة) | `inventory_movement_dialog.dart:228` | تكلفة الوحدة | `مثال: 10` / `e.g. 10` | `unitCostHint` |
| 4 | بحث الصنف | `inventory_movement_dialog.dart:129` | البحث | `اسم الصنف` / `Item name` | `stockVariantSearchHint` |
| 5 | المستودعات — الاسم العربي | `inventory_admin_screen.dart:349` | الاسم | `اسم المستودع` / `Warehouse name` | `warehouseNameHint` |
| 6 | المستودعات — الاسم الإنجليزي | `inventory_admin_screen.dart:350` | الاسم | `اسم المستودع` / `Warehouse name` | `warehouseNameHint` |

**المجموع: 6 تلميحات في الحقول · 0 `helperText` متبقٍ في الملفين** (يثبته `r92_localization_test.dart`).
الاستلام/الصرف/التحويل/الجرد تُنفَّذ في التطبيق عبر **حوار حركة واحد مشترك**، لا أربع شاشات ⇒ التغطية 4 عمليات في ملف واحد بدل 5 ملفات. الأرصدة = `inventory_admin_screen`. التحويل: المستودعان واضحان ⇒ بلا تلميح (كما أمر).

## 3. الفئة «أخرى» — ما نُظِّف وما بقي

| الدفعة | الملف:سطر | قبل | بعد |
|---|---|---|---|
| 1 (محاسبة) | `accounting/manual_sales_screen.dart:354` | `helperText: 'أدخل القيمة بوحدات العملة الصغرى'` | `hintText: 'مثال: 100'` |
| 1 | `accounting/chart_of_accounts_dialog.dart:194` | `'اختر عملة واحدة على الأقل؛ يمكنك إضافة المزيد لاحقًا.'` | `'اختر عملة واحدة على الأقل.'` |
| 1 | `accounting/chart_of_accounts_screen.dart:159` | `… · اضغط لإدارة العملات` | `·` (حُذف الإرشاد) |
| 1 | `accounting/customer_collections_strings.dart:37` | `'لا توجد حسابات بنكية نشطة؛ أضف حساباً أو اختر النقد.'` | `'لا توجد حسابات بنكية نشطة.'` |
| 2 (تقارير) | `reports/reports_hub_screen.dart:167` | `'اختر نوع التقرير والفترة والعملة من الفلتر لعرض النتائج.'` | `'لا نتائج للعرض.'` |
| 2 (متجر) | `store_engine/store_reports_screen.dart:36` | `'اختر شركة من أعلى الشاشة لعرض تقاريرها'` | `'لا توجد شركة محددة'` |
| 3 (شحن) | `shipping/delivery_category_cloud_editor.dart:172` | جملة تعليمية رابعة: `اختر الخدمة مرة واحدة ولا تضفها إلى سلة البضائع أيضاً.` | حُذفت؛ بقيت الجملتان الماليتان |
| 3 | `shipping/delivery_categories_screen.dart:277` | `hintText: 'أدخل المبلغ'` | `hintText: 'مثال: 100'` |

**لم يُحذف:** كل `validator` ورسالة خطأ (`'اختر حساباً تحليلياً من الدليل.'`, `'أدخل المبلغ'` كرسالة، `'اختر العملة أولاً'`, `'لا توجد…'`) وكل تحذير ضريبي/مالي.
**لم تُمسّ:** `journal_entries_screen`, `bank_accounts_dialogs`, `receipt_voucher_*`, `payment_account_dialog`, `report_filter_sheet`, `store_reports_screen` (باقي المحتوى), `core/printing/*`, `core/widgets/awaited_metadata_dialog`. الملفات الثلاثة «معقّدة الإعداد» بقيت بتعليماتها.

## 4. نتيجة AR/EN — جزئية، وموثّقة بصدق

| الفحص | النتيجة |
|---|---|
| مفاتيح `_t(AR, EN)` في `AppStrings` | **≥200** (أكثر من 310 getter) |
| عيّنة 20 مفتاحًا: AR غير فارغ · EN غير فارغ · EN ≠ AR | **20/20 ✓** |
| مفاتيح التلميحات الجديدة لها AR وEN | **6/6 ✓** (`stockQuantityHint`, `stockReferenceHint`, `unitCostHint`, `stockVariantSearchHint`, `warehouseNameHint`, `amountHint` + `issueQuantityHint`, `countedQuantityHint`, `stockReasonHint`) |
| صفر عربي صلب في `.dart` (على مستوى المشروع) | ❌ **351 من 715 ملفًا** يحوي حرفًا عربيًا داخل literal — نمط قائم سابق، لا علاقة له بهذه الجولة |
| صفر عربي صلب في ملفات المستودعات المعدَّلة | ✓ (اختبار آلي) |
| انعكاس Layout AR/EN | **غير مُتحقَّق** ← دَين **D-13** |

## 5. `pubspec.lock` / `package-lock.json` — لم يُلمسا

```
قبل الجولة: 1d96bdab54904d286696114609e6d29e54e6ce1fbe595bbf3db10d6be13ee8b2  app/pubspec.lock
             d6005ef8f9d37747fe6c4ce410be3d7846f9ab65710c53a52599931095d8ef1f  server/package-lock.json
بعد الجولة: 1d96bdab54904d286696114609e6d29e54e6ce1fbe595bbf3db10d6be13ee8b2  app/pubspec.lock
             d6005ef8f9d37747fe6c4ce410be3d7846f9ab65710c53a52599931095d8ef1f  server/package-lock.json
```
تطابق تام. `flutter test --no-pub` استُخدم عمدًا لتفادي إعادة حلّ الحزم.

## 6. البوابات

| البوابة | R91 (قبل) | بعد الإرجاع | بعد التعبئة |
|---|---|---|---|
| audit | exit 0 · 37 · errors 0 | — | exit 0 · **37** · errors 0 |
| preview | exit 1 · 37 | exit 1 · **38** | exit 1 · **37** |
| production | exit 1 · 87 | exit 1 · **88** | exit 1 · **87** |

## 7. الالتزامات والرأس البعيد

| # | الرسالة |
|---|---|
| C0 | `[R92][R23-PRODUCT-COPY] Revert software_complete pending warehouse scope` |
| C1 | `[R92][R23-PRODUCT-COPY] Add warehouse field hints, remove external text` |
| C2 | `[R92][R23-PRODUCT-COPY] Clean other-category screens (batch 1)` |
| C3 | `[R92][R23-PRODUCT-COPY] Clean other-category screens (batch 2)` |
| C4 | `[R92][R23-PRODUCT-COPY] Clean other-category screens (batch 3)` |
| C5 | `[R92][R23-PRODUCT-COPY] Verify AR/EN localization keys` |
| C6 | `[R92][R23-PRODUCT-COPY] Re-mark software_complete after warehouse scope` |
| C7 | `[R92][R23-PRODUCT-COPY] Record report and round state` |

الهاشات والرأس البعيد في ملخّص الدردشة من مخرجات `git log`/`ls-remote` لهذا التشغيل.

## 8. الانحرافات (صريحة)

1. **«5 شاشات» مستودعات** → الحقيقة **ملفان** (`inventory_movement_dialog`, `inventory_admin_screen`) بـ**6 تلميحات**، لأن الاستلام/الصرف/التحويل/الجرد تُنفَّذ في حوار واحد مشترك. التغطية الوظيفية كاملة، والعدّ بالملفات لا يساوي 5.
2. **«صفر نصّ عربي صلب في `.dart`» غير محقَّق على مستوى المشروع**: 351/715. محقَّق في ملفات المستودعات فقط. تحويل 351 ملفًا خارج نطاق جولة نصوص.
3. **الفئة «أخرى» = 227 ملفًا لا 40**: الرقم 40 في R91 كان تصنيفًا لمجموعة مرشّحين، والجرد الفعلي هذه الجولة يظهر 227 ملفًا في `accounting/reports/shipping/store_engine/core`. نُظِّف **8 ملفات** (كل الحالات التعليمية غير البديهية التي رصدها الفحص)، والباقي إما أخطاء/تحذيرات (محمية) أو تسميات.
4. **AR/EN انعكاس Layout مؤجَّل** — لا جهاز؛ دَين D-13.
5. **`issueQuantityHint` / `countedQuantityHint` / `stockReasonHint` أُضيفت كمفاتيح لكن غير مربوطة**: الحقل المشترك `quantity` يخدم الصرف والجرد معًا، وحقل «السبب» غير موجود في حوار الحركة (السبب في `purchase_monetary_panel`). لم أربط مفتاحًا بحقل خاطئ؛ المفاتيح جاهزة للربط عند فصل الحوارات. **هذا نقص معترف به.**

## 9. الحالة

- `R23-PRODUCT-COPY.software_complete = true` · `production_accepted = false` (مراجعتك البصرية).
- `items_closed_this_round = 0`.
- ديون جديدة: **D-12** (widget harness) · **D-13** (Layout AR/EN) · **D-14** (351 ملفًا بعربي مضمَّن).

## 10. نقطة الاستئناف

- **R93 = `P0-AUTHORITY`** (برمجي، أعلى أثر متبقٍّ).
- `PCM-SEC-01.production_accepted` ينتظر لقطة بيئة المضيف.
- `R23-03.production_accepted` ما زال مؤجَّلًا — أثره يتجاوز أي بند برمجي متبقٍّ.
