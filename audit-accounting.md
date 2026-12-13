# تقرير مراجعة جودة البرمجيات — المحاسبة وسلامة الأرقام

**المحور:** المحاسبة وسلامة الأرقام فقط  
**المستودع المفحوص:** `/home/ubuntu/audit-project`  
**تاريخ الفحص:** 2026-10-19  
**الحكم:** **FAIL**  
**الدرجة:** **5.0/10**

## 1. نطاق المراجعة ومنهجها

فُحصت فعلياً مخططات SQLite والمهاجرات وخدمات المحاسبة والمخزون والمبيعات والعملات والتقارير والشراء والاختبارات. لم تُعدّل شيفرة الإنتاج. شملت المراجعة:

- دليل الحسابات، القيود اليومية مزدوجة القيد، الحسابات القابلة للترحيل، العكس والتدقيق.
- الفترات المحاسبية والإغلاق ومنع الترحيل في الفترة المغلقة.
- العملة الوظيفية والعملات الصغرى ومعدلات الصرف التاريخية والتقريب.
- الفواتير والتحصيل والمرتجعات والمخزون والتكلفة المرجحة والدفعات للموردين.
- الضرائب/الضريبة على القيمة المضافة، التقارير، التوازن، الدقة العشرية، وعزل الشركات.
- أوامر تحقق آمنة: `npm run build` و`npm test` والاختبارات المستهدفة وفحص المصدر وGit.

## 2. ملخص تنفيذي

يوجد أساس محاسبي جيد ومثبت جزئياً: القيد المزدوج يفرض أن كل سطر مدين أو دائن وليس كليهما، ويمنع القيد غير المتوازن، ويربط الحساب بالشركة، ويمنع تعديل القيد المرحّل؛ كما أن إغلاق الفترة، العكس، المخزون ذي الكلفة المرجحة، الاقتباس متعدد العملات، والتحصيل لها اختبارات محلية ناجحة. لكن لا توجد طبقة ضرائب أو سياسة ضريبة قابلة للتنفيذ، واختبارات المستودع لا تمر بالكامل، كما أن بعض سلامة الشركة/المخزون لا تُفرض كاملة في مخطط قاعدة البيانات. لذلك لا يمكن اعتماد الإصدار كمحاسبة جاهزة للإطلاق.

## 3. الأدلة التنفيذية

| الدليل | النتيجة |
|---|---|
| `server/src/accounting/accounting.service.ts:114-143` | التحقق الخدمي يفرض العملة الوظيفية، 2–200 سطر، أعداداً صحيحة آمنة، سطراً مديناً أو دائناً فقط، وتساوي مجموع المدين والدائن. |
| `server/src/migrations/011_double_entry.ts:25-76` | مخطط/Triggers يفرض FK للشركة والحساب، عدم تعديل/حذف القيد المرحّل، حد السطرين، توازن القيد، حساباً نشطاً قابلاً للترحيل، ومنع الترحيل داخل فترة مغلقة. |
| `server/src/accounting/accounting.service.ts:220-240` و`server/src/migrations/009_companies_accounts.ts:190-198` | إغلاق الفترة يرفض المسودات ويتحقق من التداخل ويسجل المدقق؛ الفترة المغلقة غير قابلة لإعادة الفتح. |
| `server/src/migrations/017_multi_currency.ts:2-39` و`server/src/accounting/currency.service.ts:63-77` | العملات لها `minor_unit`، ومعدلات الصرف تاريخية غير قابلة للتعديل، والتحويل يستخدم BigInt وتقريب half-up. الاختبار المستهدف نجح في التحويل والتقريب وتجميد التاريخ. |
| `server/src/migrations/012_sales_invoices.ts:9-12,64-80` | إجمالي الفاتورة يساوي `subtotal_minor`، وسطور الفاتورة immutable بعد الإصدار، والعملة يجب أن تطابق العملة الوظيفية. |
| `server/src/migrations/010_warehouse_inventory.ts:18-57` و`server/src/migrations/014_inventory_ledger.ts:35-53` | مخزون integer بوحدات صغرى، منع الرصيد السالب، حركة immutable، ومتوسط تكلفة مرجح مع Trigger تحديث الرصيد. |
| `server/src/accounting/financial-reporting.service.ts:61-105` | التقارير تحوّل أرصدة الميزانية بسعر نهاية الفترة وتدفقات الدخل بسعر الحركة، وتعرض translation adjustment و`balanced`. توجد اختبارات تغطية محدودة فقط لهذا المسار. |
| أمر `npm run build` من `/home/ubuntu/audit-project/server` | **نجح**: TypeScript build exit code 0. |
| أمر `npm test` من `/home/ubuntu/audit-project/server` | **فشل**: 102 اختباراً، 93 نجاحاً، 9 إخفاقات، 0 متخطى؛ exit code 1. |
| أمر الاختبارات المستهدفة `node --test test/accounting-period.test.mjs test/database.test.mjs test/accounting*.test.mjs test/inventory*.test.mjs test/currency*.test.mjs` | **12/14 ناجحة**؛ إخفاقان في `test/database.test.mjs` بسبب توقع 34 migration بينما الفعلي 35 (`035_sync_transport`). اختبارات الفترة والعملات والمخزون الأساسية نجحت. |
| `server/test/database.test.mjs:15-19,50-53` مع النتيجة `actual 35 !== expected 34` | عدم اتساق مثبت بين migration registry والاختبارات/العقد؛ يلوث بوابة الإصدار واختبارات الاستعادة. |
| `server/test/restore.test.mjs:56,83,111` مع النتيجة `actual 35 !== expected 34` | ثلاث مجموعات restore تفشل بسبب نفس عدم اتساق قائمة migrations؛ الاستعادة لا يمكن اعتمادها من الاختبار الحالي. |
| `server/src/migrations/012_sales_invoices.ts:10-12,64-73` و`rg -n -i 'tax|vat|ضريب...'` | لا حقول tax/VAT ولا tax lines ولا tax accounts ولا tax calculation/rounding ولا ضريبة في إصدار الفاتورة؛ الإجمالي مضبوط على subtotal فقط. |
| `server/src/migrations/027_purchase_returns.ts:4-12` | `purchase_returns.warehouse_id` نص بلا FK مركب `(company_id,warehouse_id)`؛ لا يفرض المخطط أن المستودع تابع للشركة نفسها، بخلاف بعض مسارات المبيعات/المخزون. |
| `server/src/migrations/024_purchase_receipts_lots.ts` و`026_purchase_receipt_variances.ts` | سطور استلام الشراء لا تحمل `company_id` مستقلاً، والربط يعتمد على receipt/order؛ سلامة العزل المباشر عبر DB ليست مكتملة كقيد مستقل. |
| `server/src/migrations/003_commerce.ts:50-67` | سجل `audit_log` منشأ، لكن لا يظهر Trigger يمنع UPDATE/DELETE عليه؛ سلامة الدليل التاريخي تعتمد على صلاحيات التطبيق/الوصول إلى DB وليست immutable على مستوى المخطط. |
| `server/src/migrations/017_multi_currency.ts:22-23` و`server/src/accounting/currency.dto.ts:3-7` | API يحد البسط/المقام إلى `Number.MAX_SAFE_INTEGER`، لكن SQLite `INTEGER` لا يفرض ذلك؛ الإدخال المباشر بأعداد 64-bit قد يتجاوز الدقة الآمنة عند تحويله لاحقاً إلى JS Number. |
| `git status --short` بعد الفحص | لم تُعدّل ملفات الإنتاج؛ كان `audit-architecture.md` غير متتبع قبل كتابة هذا التقرير، والتقرير نفسه هو artifact المراجعة. |

## 4. الفجوات المصنفة

### P1 — عالية / مانعة لاعتماد محاسبة إنتاجية

#### P1-01 — محرك الضرائب والفاتورة الضريبية غير موجود (مثبت)

- **الدليل:** `server/src/migrations/012_sales_invoices.ts:10-12` يجعل `total_minor=subtotal_minor` ولا توجد tax columns؛ `:64-73` يتحقق من مجموع السطور فقط. البحث عن `tax|vat|ضريب` في المصدر لا يعثر على تنفيذ محاسبي؛ الوثائق نفسها تقول إن سياسة الضرائب والفاتورة المحلية لم تعتمد.
- **الأثر:** لا يمكن حساب/تقريب/تسجيل ضريبة، فصل صافي المبيعات عن الضريبة المستحقة، رد الضريبة، أو إخراج تقرير ضريبي. قد تكون الفاتورة صحيحة تجارياً فقط إذا كانت الضريبة خارج نطاق المنتج، وهذا غير قابل للتحقق من المستودع.
- **المطلوب:** اعتماد jurisdiction والسياسة أولاً، ثم tax codes/rates/effective dates/exemptions، سطور الضريبة، قواعد rounding على مستوى السطر/الفاتورة، حسابات tax payable، المرتجع/الإشعار الدائن، tax reports، واختبارات حدودية.

#### P1-02 — بوابة الاختبارات والاستعادة فاشلة (مثبت)

- **الدليل:** `npm test`: 93/102 نجاحاً و9 إخفاقات، exit 1. الاختبار المستهدف: 12/14؛ `test/database.test.mjs:19` و`:50` و`test/restore.test.mjs:67,98,133` تفشل بـ`35 !== 34` لأن `database.service.ts` يسجل migration `035_sync_transport` بينما التوقعات القديمة تتوقف عند `034_manual_shipments`.
- **الأثر:** لا توجد شهادة regression كاملة لسلامة schema/restore قبل الإطلاق. هذا ليس دليلاً على فساد كل قيد، لكنه فشل إطلاق مثبت ولا يجوز وصف المستودع بأنه أخضر.
- **المطلوب:** تحديث عقد قائمة migrations والاختبارات/fixtures أو إصلاح registry وفق قرار migration واضح، ثم إعادة تشغيل الاختبار الكامل وrestore من migration صفر مع checksum وforeign keys.

#### P1-03 — سلامة عزل الشركة في مسارات الشراء ليست enforced بالكامل في DB (مثبت بنيوياً، أثر الاستغلال المحتمل يحتاج اختباراً تكاملياً)

- **الدليل:** `server/src/migrations/027_purchase_returns.ts:4-12` يملك `company_id` و`warehouse_id TEXT` دون FK مركب للشركة/المستودع. كما أن `024_purchase_receipts_lots.ts`/`026_purchase_receipt_variances.ts` تعتمد على receipt/order ولا تضيف invariant مركباً مستقلاً للشركة.
- **الأثر المحتمل:** إدخال أو ترحيل بيانات مباشرة/مسار جديد قد يربط مستند شركة بمستودع شركة أخرى أو يترك سطر variance خارج scope؛ التطبيق الحالي يقوم ببعض التحقق، لكن قاعدة البيانات ليست خط الدفاع الأخير المتسق مع `sales_returns` و`inventory_movements`.
- **المطلوب:** إضافة FKs مركبة وCHECKs/Triggers لكل receipt/return/variance/payment، اختبار mutation مباشر عبر SQLite، وفحص كل journal source للتأكد من تطابق الشركة والعملاء/الموردين/المستودعات.

### P2 — متوسطة

#### P2-01 — الدليل المحاسبي وسجل التدقيق غير immutable على مستوى DB (مثبت بنيوياً)

- **الدليل:** `server/src/migrations/003_commerce.ts:50-67` ينشئ `audit_log` ولا يظهر Trigger `BEFORE UPDATE/DELETE` للسجل، بينما القيود/الحركات/الفواتير تملك حماية صريحة من التعديل أو الحذف.
- **الأثر:** إذا حصل وصول DB أو مسار إداري غير متوقع يمكن حذف/تعديل الدليل، فتضعف non-repudiation والمراجعة اللاحقة.
- **المطلوب:** Triggers منع UPDATE/DELETE، أو append-only writer منفصل/جدول hash chain، مع اختبار صلاحية/restore وتوثيق retention.

#### P2-02 — حد الدقة في معدلات الصرف غير متسق بين API وSQLite (مثبت بنيوياً، المسار المباشر غير مثبت الاستعمال)

- **الدليل:** `017_multi_currency.ts:22-23` يكتفي `INTEGER > 0`، بينما `currency.dto.ts:5-7` يفرض `Number.MAX_SAFE_INTEGER`. `currency.service.ts:67-75` يحول النتيجة إلى Number ولا يتحقق من أن numerator/denominator الناتجين أنفسهما safe قبل إرجاعهما.
- **الأثر:** قيم 64-bit المدخلة خارج API قد تفقد bits عند عبورها إلى JS، فتنتج rate/quote غير قابل لإعادة الإنتاج. هذا خطر دقة وليس فشلاً مثبتاً لمسار HTTP الحالي.
- **المطلوب:** CHECK على الحدود المدعومة أو تخزين/قراءة نصية/BigInt كاملة، validate قبل Number conversion، اختبارات قيم قصوى واختبار round-trip.

#### P2-03 — تغطية التقارير والتوازن غير كافية (مثبت من الاختبارات المتاحة، خلل حسابي محدد غير مثبت)

- **الدليل:** توجد شيفرة التقارير في `financial-reporting.service.ts:61-105` و`accounting.service.ts:177-218`، لكن الاختبارات المستهدفة التي شُغلت لا تتضمن suite مستقلة لميزان المراجعة/P&L/الميزانية متعددة العملات، ولا اختباراً يثبت invariant `total debit = total credit` عبر كل report currencies ومراكز التكلفة والفترات.
- **الأثر:** لا يمكن اعتماد report correctness اعتماداً كاملاً، خصوصاً مع تحويل العملات، translation adjustment، opening balances، وفلاتر cost center.
- **المطلوب:** golden fixtures بقيود متعددة العملات/مراكز تكلفة وفترة مغلقة، assertions على كل subtotal والمجموع والتوازن، واختبارات CSV/export وعدم تسرب الشركات.

#### P2-04 — المشتريات والعمولات تحتاج reconciliation محاسبي رسمي (مثبت كفجوة نطاق، وليس فساداً مثبتاً)

- **الدليل:** توجد قيود purchase receipt/return/supplier payment (مثلاً `purchase-order.service.ts:127-145`) لكن لا يوجد في المصدر tax/commission mapping كامل، والوثائق (`docs/domain-engines.md`) تصرح بأن عمولة البنك/بوابة الدفع/المندوب وقيدها ومصالحتها غير مكتملة.
- **الأثر:** قد تتطابق أرصدة المخزون والدائنين في السيناريوهات المختبرة، لكن لا توجد مصالحة end-to-end للمورد/العمولة/الضريبة مع دفتر الأستاذ.
- **المطلوب:** تعريف ownership لكل مصدر قيد، reconciliation report يطابق receipt/return/payment مع journal، وفشل مغلق عند أي orphan أو variance غير معالج.

### P3 — منخفضة / تحسينات

#### P3-01 — رفض الفترة ذات اليوم الواحد زائد عن الحاجة

- **الدليل:** `accounting.service.ts:223-224` يرفض `from===to` رغم أن التحقق العام يدعم تواريخ يومية. ليس خطراً توازناً مثبتاً، لكنه يحد فترات يوم واحد دون دليل على سياسة مالية.
- **الإجراء:** اعتماد سياسة صريحة أو السماح بيوم واحد مع اختبار الحدود.

#### P3-02 — تنسيق الوحدات الصغرى للمستخدم غير موحد في هذا المحور

- **الدليل:** التخزين والتقارير كلها `*_minor`، لكن لا يظهر في طبقة التقرير المعروضة contract واحد يرفق `minorUnit`/formatted decimal بكل مخرج. لا يثبت فساداً حسابياً، لكنه قابل لتفسير خاطئ للأرقام (خصوصاً JOD/KWD/BHD ذات 3 منازل).
- **الإجراء:** إرجاع currency metadata في كل تقرير/فاتورة وتحديد rounding/display contract.

## 5. ما هو مثبت وما هو محتمل وما لا يمكن التحقق منه

### مثبت

- Build الخادم ناجح.
- قواعد القيد المزدوج الأساسية، العملة الوظيفية، منع تعديل القيود المرحّلة، منع القيد في الفترة المغلقة، العكس، مخزون integer/weighted cost، والتحويل rational لها شيفرة واضحة واختبارات أساسية ناجحة.
- الضرائب غير منفذة كمحرك/حقول/تقارير.
- `npm test` فاشل (93/102) بسبب عدم اتساق migration المتوقع/الفعلي، ومنه 3 restore failures و2 database failures على الأقل في نطاق المحاسبة/الاستعادة.
- بعض FKs المركبة الخاصة بمسارات الشراء غير موجودة.
- audit_log لا يظهر له منع DB للتعديل/الحذف.

### محتمل ويحتاج اختباراً تكاملياً

- استغلال FK المركب الناقص لربط مستند شراء بمستودع شركة أخرى؛ الخدمة قد تمنعه في المسارات الحالية، لذلك لم يُصنّف كاختراق مثبت.
- فقدان دقة rate عند إدخال SQLite INTEGER خارج safe integer عبر DB مباشرة؛ API يمنع ذلك، لذا الأثر HTTP الحالي غير مثبت.
- اختلاف تقارير multi-currency/cost-center في حالات مركبة؛ يلزم golden fixtures لاستخراج رقم خاطئ محدد.

### غير قابل للتحقق من المستودع وحده

- الالتزام القانوني بمعدل/إعفاء/رقم فاتورة ضريبية لولاية بعينها؛ لا توجد سياسة jurisdiction معتمدة أو بيئة إنتاج.
- صحة بيانات الإنتاج، ترحيل opening balances، أرصدة البنوك/الموردين الفعلية، وتسوية مزود دفع خارجي.
- جاهزية Node/SQLite الإنتاجية وbackup restore بعد إصلاح الاختبارات؛ الاختبار الحالي يفشل ولا توجد شهادة staging قابلة للاعتماد.

## 6. نقاط قوة تستحق الحفاظ عليها

1. `postEntryInTransaction` وTrigger `journal_post_validate` يطبقان توازناً حقيقياً، لا مجرد حساب واجهة.
2. السجلات المرحّلة والفواتير والحركات المخزنية ومعدلات الصرف التاريخية محمية من التعديل في DB.
3. الاستعمال الواسع لـ integer minor units، safe-integer checks، وBigInt في تحويل العملات يقلل أخطاء floating point.
4. اختبار الفترة يثبت رفض المسودة، تسجيل actor، عدم إعادة الفتح، وعزل الشركة؛ واختبارات المخزون تثبت عدم oversell والتكلفة المرجحة وidempotency.
5. التقرير يعرض `balanced` وtranslation adjustment بدلاً من إخفاء الفرق.

## 7. خطة إغلاق تنفيذية مرتبة

1. **P0-style release stop (قبل أي RC):** اعتبر البوابة FAIL، ثبّت فشل `npm test` في CI، ولا تعتمد أي نتيجة queued أو وثيقة سابقة كنجاح. أصلح عقد migration `035_sync_transport` ثم شغّل 102+ اختباراً وrestore من migration صفر.
2. **اعتماد مالي/ضريبي:** وثّق الولاية، طريقة tax-inclusive/exclusive، tax point، الإعفاءات، rounding، invoice numbering، credit note، ومعدلات effective dates. لا تُكتب افتراضات ضريبية من دون هذا القرار.
3. **تنفيذ P1-01:** أضف tax code/rate/version، tax lines وtax accounts، تحقق subtotal/net/tax/gross، قيد الضريبة، مرتجع الضريبة، وتقرير tax control account؛ أضف property tests للحدود والتقريب.
4. **إغلاق عزل DB P1-03:** أضف FKs مركبة `(company_id,warehouse_id)` وبقية company-scoped relations لمسارات receipt/return/variance، وTriggers تمنع mismatch بين journal/source/company. اختبر إدخال SQL مباشر وليس API فقط.
5. **تقوية الدليل P2-01:** اجعل `audit_log` append-only على مستوى SQLite مع hash/retention policy واختبارات UPDATE/DELETE وrestore.
6. **تقوية الدقة P2-02/P3-02:** اجعل حدود rate متطابقة بين DTO وDB، احتفظ بالحساب BigInt حتى boundary، وأضف `currency/minorUnit` إلى مخرجات التقارير والفواتير.
7. **اختبارات التقارير P2-03:** ابنِ fixture مرجعي يضم JOD/USD، معدلات تاريخية، قيداً عكسياً، فترة مغلقة، cost centers، افتتاحي، tax، inventory وsupplier payment؛ تحقق trial balance/P&L/balance sheet وCSV بالتفصيل.
8. **Reconciliation P2-04:** أضف تقرير orphan journals وreceipt/return/payment reconciliation ومصالحة المخزون إلى GL، مع fail-closed عند variance، ثم نفذ staging بدون بيانات إنتاج.
9. **بوابة الإصدار النهائية:** `npm run build`، `npm test` صفر failures، فحوص migration/checksum/foreign keys، restore verified، اختبارات التقارير/الضرائب، وموافقة مالية/ضريبية موثقة. عند غياب أي منها تبقى **CONDITIONAL/FAIL** ولا تُرفع إلى PASS.

## 8. الحكم والدرجة

- **القيود اليومية والدليل:** 7.5/10 — أساس قوي ومثبت، مع فجوة append-only للتدقيق.
- **الفترات:** 8/10 — الإغلاق والمنع والعزل مثبتة، مع نقص اختبارات التقرير/التاريخ المركب.
- **العملة والدقة:** 7/10 — rational/BigInt/minor units جيدة، مع DB/API safe-integer mismatch وتغطية edge cases محدودة.
- **المخزون:** 7/10 — integer/weighted cost/oversell/idempotency جيدة، مع نقص DB company invariants في الشراء.
- **الضرائب والتقارير:** 1.5/10 — الضرائب غير موجودة، وتقارير multi-currency غير مغطاة بما يكفي.
- **سلامة الإصدار:** 2/10 — build ينجح لكن الاختبار الكامل يفشل 9 مرات.

**النتيجة المجمعة: 5.0/10. الحكم النهائي: FAIL.**
