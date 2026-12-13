# R83-HALT — توقّف الجولة 83: فشل اختبار العزل بعد إصلاح التهيئة

الفرع: `fix/production-closure-round-074` · خط الأساس: `2478a45` · التاريخ: 2026-11-24
البند: `LEGACY-R23-03` · `TASKS.json`: **لم يُمسّ** · إغلاق: **0**
**سبب الإيقاف:** بعد إصلاح التهيئة (المهمة أ) بقي `return-refund-isolation.test.mjs` **0/3**، وأُطلق HALT وفق القاعدة السارية، **بلا تشخيص وتجاوز**.

---

## 1. المهمة أ — إصلاح التهيئة: ما نُفِّذ فعلًا

**الاختيار: (أ) — حساب نقدي واحد لكل شركة.** السبب: المخطط يحمل `UNIQUE(company_id,system_key)` على `accounts` (009:27)، والمهاجرة 009 تُنشئ أصلًا حساب الصندوق لكل شركة (`company-N:1100`, `system_key='cash'`). فبدل إنشاء حساب ثانٍ، أُخذ الحساب الموجود من المهاجرة، **ولم يُدرج أي صف حساب جديد**.

| البند | قبل (R82) | بعد (R83) |
|---|---|---|
| حساب الصندوق | `INSERT` حساب جديد `acc-<suffix>` بـ`system_key='cash'` | **لا إدراج** — يُقرأ `company-N:1100` الناتج من 009 |
| المخزن | `INSERT INTO warehouses(id,company_id)` | صف كامل بالأعمدة الإلزامية (`code,name_ar,name_en,inventory_account_id,...`) |
| العميل | `receivable_account_id = acc-<suffix>` | `company-N:1200` (حساب المدينون الحقيقي) |
| القيد | لا يوجد | `journal_entries` بحالة `posted` (شرط `sales_return_validate`) |
| الفاتورة | 8 أعمدة | الأعمدة الإلزامية + `source_type`, `tax_policy_revision`, `settlement_method`, `tax_display_mode` |
| إيصال العميل | بلا `mode` | `mode='paid'` (شرط `CHECK(mode IN ('paid','credit'))`) |
| تأكيدات العزل | — | **لم يتغيّر حرف واحد منها** |

إصلاح التهيئة **نجح في إزالة سبب R82**: خطأ `UNIQUE constraint failed: accounts.company_id, accounts.system_key` لم يظهر بعدها إطلاقًا.

## 2. ما فشل بعد الإصلاح (السبب الجديد)

```
# tests 3 · # pass 0 · # fail 3
error: "CHECK constraint failed: source_type IN ('store_order','manual_admin')"
```

الخطأ منقول من قيد مخطط حقيقي على `orders.source_type`، والتهيئة استخدمت القيمة `'manual'` غير المسموحة. أي أنه — كسابقه — **فشل في تهيئة الاختبار لا في حارس العزل**، ولم يُنفَّذ أي استدعاء خدمة في الحالات الثلاث.

## 3. التصنيف والقرار

| السؤال | الجواب |
|---|---|
| هل فشل حارس عزل؟ | **غير معلوم** — لم يُنفَّذ أي استدعاء بعد |
| هل فشل اختبار عزل إلزامي؟ | **نعم** بصيغة القاعدة: الملف المكلَّف بإثبات العزل **أحمر** بعد إصلاح التهيئة |
| ماذا فعلت؟ | **HALT** وفق أمرك: «لا توقّف إلا لفشل جديد في اختبار عزل بعد إصلاح التهيئة (HALT مرة أخرى، R83-HALT.md)» و«لا تُشخِّص وتتجاوز» |
| هل أصلحت `source_type` وتابعت؟ | **لا.** إصلاحه كان سطرًا واحدًا، لكن تجاوزه بعد HALT هو بالضبط ما منعته القاعدة |

## 4. ما لم يُنجز في هذه الجولة

| المهمة | الحالة |
|---|---|
| أ — إصلاح التهيئة | **نُفِّذ** (وأزال سبب R82) |
| ب — عزل الخدمة 3/3 | **فشل: 0/3** |
| ج — `return-refund-isolation-http.test.mjs` | **لم يُنشأ** (توقّف قبل المهمة ج) |
| د — دورة 7 خطوات + `evidence` | **لم يبدأ** — صفر ملفات في `rounds/083/evidence/` |
| هـ — تحديث `TASKS.json` لـR23-03 | **لم يُنفَّذ** — `software_complete` ما زال `false` |
| البوابات | **40 / 90 كما هي — لم تنخفض** |

## 5. أرقام الجولة (فعلية، من أوامر هذا الدور)

| الفحص | النتيجة |
|---|---|
| `npm run build` | **0** |
| `npm run lint` | **0** |
| `return-refund-isolation.test.mjs` | **3 tests / 0 pass / 3 fail** |
| `npm test` | **1012 tests / 1009 pass / 3 fail / 0 skipped — exit 1** |
| الاختبارات الفاشلة | isolation: a company-B employee cannot read, review or refund a company-A return · isolation: company-B ownership never resolves a company-A order, and B keeps its own cycle · isolation: a refund summary exposes only the requested company rows |
| `--mode audit` | exit 0 · errors **0** · software_open 40 |
| `--mode preview` | exit 1 · errors **40** (لم تنخفض) |
| `--mode production` | exit 1 · errors **90** (لم تنخفض) |
| `TASKS.json` | **صفر تغيير** |

## 6. اقتراح واحد للقرار (غير منفَّذ)

إصلاح `source_type` إلى القيمة المسموحة `'manual_admin'` في التهيئة فقط، تمامًا كما فُعل بـ`mode='paid'`. تقديري أن هذا آخر عائق تهيئة، لأن كل الأخطاء حتى الآن من قيود مخطط حقيقية والتهيئة تتقدّم عمودًا بعد عمود. **لن أفعله بلا إذن.**

## 7. الخيارات أمامك

| الخيار | الوصف |
|---|---|
| **أ** | السماح بإكمال إصلاحات التهيئة فقط (قيم مسموحة من المخطط) وتشغيل 3/3، ثم المضي إلى ج-د-هـ في نفس الجولة |
| **ب** | نقل اختبار العزل إلى مستوى HTTP مباشرة (يُلغي حاجة معظم تهيئة المخطط لأن الطلبات تمرّ بمسارات المنتج) |
| **ج** | الإبقاء على الملف أحمر على الفرع ونقل R23-03 إلى جولة لاحقة |

## 8. نقطة الاستئناف

`HEAD` على الفرع عند الإيقاف: `2478a452b7ac029f0a4b41fa902a47e3f4c41896`. `TASKS.json` مصون، لا دمج، لا `production_accepted`. الجولة 83 لم تُنتج انخفاضًا في البوابات: **preview 40 · production 90**.
