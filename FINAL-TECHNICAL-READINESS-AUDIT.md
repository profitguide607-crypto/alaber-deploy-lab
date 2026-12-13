# التقرير الفني الموحد لجاهزية الإطلاق

**المستودع:** `/home/ubuntu/audit-project`  
**نقطة الفحص:** commit `4382642b65961fb48d1639022cc9a01b2047f46f` كما ورد في تقرير الجودة  
**تاريخ التقييم:** 2026-10-19  
**عدد المراجعات المستقلة:** 7  
**طبيعة التقرير:** تجميع محايد للأدلة الواردة في تقارير المحاور السبعة؛ لم يُعدّل كود الإنتاج أثناء التدقيق.

> **الحكم المختصر:** **No-Go / FAIL**. توجد بوابة خادم حمراء مثبتة، وفجوات P0 في مسار المزامنة، وفجوات P1 تمس عزل الشركات، النسخ الاحتياطية، الضرائب، CI وFlutter. لا يوجد أساس أدلة يسمح بإعلان جاهزية إنتاجية أو رفع الدرجة إلى 10/10.

---

## 1. النطاق والقيود

### 1.1 النطاق

شمل التقييم:

- تطبيق Flutter داخل `app/`، بما في ذلك التوطين وRTL/LTR وUX والتخزين المحلي وoffline/outbox.
- خادم NestJS/TypeScript داخل `server/`، بما في ذلك المصادقة، الصلاحيات، المحاسبة، التجارة، المشتريات، المزامنة، التقارير وواجهات API.
- مخطط SQLite والهجرات والـchecksums والنسخ الاحتياطي والاستعادة وعزل الشركات.
- الاختبارات وCI/CD والتغطية وسلسلة الإمداد وقابلية إعادة الإنتاج.
- المخاطر التشغيلية المطلوبة قبل الإنتاج: restore drill، TLS/headers، rate limiting، artifact provenance، المراقبة والتراجع.

### 1.2 القيود المنهجية

- لم يُعدّل كود الإنتاج أو الاختبارات لإخفاء الفشل؛ التقارير السبعة هي مصدر الأدلة الأساسي.
- `npm ci --ignore-scripts --no-audit --no-fund` و`npm run lint` نجحا، لكن `npm test` فشل: **93 ناجحاً و9 فاشلة من 102، exit 1**. تكرر الفشل مع `--test-concurrency=1`.
- Flutter وDart غير مثبتين في بيئة التدقيق؛ محاولات `flutter analyze` و`flutter test` و`flutter build web --release` انتهت بـ`exit 127` قبل تنفيذ الاختبارات. لذلك لا تُعد النتيجة فشلاً للكود نفسه، لكنها **غياب دليل إغلاق**.
- لا توجد في الأدلة الحالية شهادة staging/production قابلة لإعادة الإنتاج لـTLS، WAF، HSTS، DAST، restore drill دوري، أجهزة فعلية، قارئ شاشة أو اختبار بصري RTL/LTR.
- النجاح التاريخي الموثق في `docs/p0-flutter-ci-validation-2026-10-19.md` لا يثبت النسخة الحالية ولا يعوّض اختباراً يربط النتيجة بالـSHA الحالي.
- الأدلة الساكنة تثبت بنية ومخاطر محتملة، لكنها لا تثبت وحدها استغلالاً إنتاجياً أو تلف بيانات حالي. وُسمت البنود صراحة: **مثبت، محتمل/مثبت تصميمياً، غير قابل للتحقق**.

---

## 2. الملخص التنفيذي

### نقاط قوة مثبتة

1. TypeScript strict وlint/build للخادم يعملان؛ `npm audit --omit=dev --audit-level=high` أعاد صفر ثغرات في هذه اللقطة.
2. الهجرات مركزية وتستخدم checksums ومعاملات، مع `foreign_keys=ON` و`busy_timeout`.
3. توجد قواعد محاسبية قوية جزئياً: القيد المزدوج، منع القيد غير المتوازن، إغلاق الفترات، حماية القيود المرحّلة، وحدات العملة الصغرى وBigInt/half-up.
4. المصادقة تستخدم JWT تحققاً صريحاً، وتدوير refresh مع كشف reuse، وكلمات مرور scrypt؛ SQL المراجع parameterized، وطبقة egress/SSRF وHMAC للـwebhook موجودة.
5. توجد بنية أولية للتطبيق المحلي وoutbox وRepository، وحالات loading/error/empty أساسية، وتوطين عربي/إنجليزي واختبارات responsive أولية.

### ما يمنع القرار الإيجابي

- **بوابة الاختبارات حمراء:** mismatch مثبت بين 35 migration فعلياً و34 متوقعة، مع فشلي API/company-scoped وفشل backup/restore غير مغلقة السبب بالكامل.
- **المزامنة ليست مساراً تشغيلياً كاملاً:** لا wiring فعلي لـ`SyncEngine` في lifecycle/connectivity، وتُسجل عمليات محلية لأنواع يرفضها الخادم، كما أن حدود الذرية والاسترداد بعد crash غير مكتملة.
- **عزل الشركات غير مكتمل:** التسجيل ينشئ customer/account عبر `CROSS JOIN` لكل الشركات، وجداول sync لا تحمل company scope علائقياً؛ بعض مسارات الشراء تفتقد FKs مركبة.
- **الضرائب غير منفذة:** لا tax codes/rates/tax lines/accounts/effective dates/تقارير ضريبية؛ الفاتورة تربط `total_minor` بـ`subtotal_minor`.
- **الحماية التشغيلية غير كافية:** backup plaintext افتراضي، rate limiting العام غير موجود، وسياسة TLS/headers/edge غير مثبتة.
- **دليل Flutter وCI غير كافٍ:** لا Flutter PR gate، لا coverage threshold/upload، artifact upload اختياري ولا SBOM/provenance ظاهرة، ولا تحقق بصري/يدوي حالي.
- **UX تحمل مخاطر قرار المستخدم:** stale/offline غير واضح، ترجمة عربية/إنجليزية غير متسقة، وحالات الأخطاء/الفارغ/الوصول الشامل غير مكتملة.

---

## 3. مصفوفة درجات المحاور

| المحور | الدرجة /10 | حالة المراجع | أساس الدرجة | بوابة المحور |
|---|---:|---|---|---|
| العمارة وجودة الكود | 4.0 | FAIL | coupling قوي بSQLite، خدمات كبيرة، migration drift، Flutter غير متحقق | FAIL |
| المحاسبة وسلامة الأرقام | 5.0 | FAIL | أساس قيد مزدوج جيد، لكن الضرائب غير موجودة، الاختبارات حمراء، دقة/تقارير ناقصة | FAIL |
| قاعدة البيانات والهجرات | 5.5 | FAIL | migrations/checksum وbackup primitives جيدة، لكن sync isolation/atomicity وrestore contract ناقصة | FAIL |
| المزامنة والعمل دون اتصال | 3.0 | FAIL | outbox أولي، بلا runtime wiring أو adapters كافية أو retry/conflict resolution | FAIL |
| الأمن والخصوصية | 5.0 | FAIL | auth/egress جيدة نسبياً، لكن cross-company materialization وbackup/rate-limit فجوات P1 | FAIL |
| الاختبارات وCI/CD | 3.5 | FAIL | lint/audit/guards ناجحة، لكن 9 failures ولا Flutter PR gate/coverage/provenance | FAIL |
| تجربة المستخدم وFlutter | 6.2 | CONDITIONAL | أساس حالات/توطين/responsive، لكن offline/locale/manual evidence غير مكتمل | CONDITIONAL |
| **المتوسط الحالي** | **4.6** | **No-Go** | المتوسط الحسابي الموضح أدناه، مع override إلزامي عند P0/P1 | **FAIL** |

### معادلة مستوى الإنجاز الحالي

تم استخدام متوسط حسابي متساوي للأدلة السبعة، من دون رفع أي محور بسبب وثائق تاريخية:

```text
المستوى = (4.0 + 5.0 + 5.5 + 3.0 + 5.0 + 3.5 + 6.2) ÷ 7
        = 32.2 ÷ 7
        = 4.6 / 10
```

هذا رقم **وصف للحالة الحالية وليس احتمال نجاح**. حتى لو ارتفع المتوسط، يبقى القرار No-Go عند وجود P0 مفتوح، أو P1 يمس سلامة البيانات/الخصوصية/المحاسبة، أو فشل بوابة الاختبار.

---

## 4. قرار Go/No-Go

### القرار الصريح: **No-Go / FAIL**

لا يُسمح بطرح إنتاجي عام أو إعلان offline-first/مزامنة رسمية قبل تحقق جميع الشروط التالية على SHA المرشح:

1. `npm ci` ثم `npm run lint` ثم `npm test` بنجاح كامل، مع عزل فشلي `api.test.mjs` و`company-scoped-api.test.mjs` وفشل backup-retain، وليس فقط تغيير الرقم 34 إلى 35.
2. قرار موثق حول إدراج migration `035_sync_transport`، ومصدر واحد للـregistry والـfixtures والـbackup metadata والـrestore checksums.
3. إغلاق P0 للمزامنة: runtime wiring، adapters أو منع صريح للأنواع غير المدعومة، transaction/outbox ذرية، واسترداد `sending` بعد crash.
4. إغلاق P1 لعزل الشركات والنسخ الاحتياطية والـrate limiting والضرائب أو اعتماد نطاق منتج موثق يستبعدها صراحة مع قبول مخاطر مناسب؛ الأدلة الحالية لا تبرر هذا الاستثناء.
5. تشغيل Flutter/Dart رسمي على SHA الحالي، وحفظ `flutter analyze` و`flutter test --coverage` و`flutter build web --release` وAndroid build، مع فحص يدوي RTL/LTR/accessibility والشبكات.
6. اجتياز اختبارات pre-production والـrestore drill وDAST/TLS، ثم طرح canary قابل للتراجع مع مراقبة ومؤشرات نجاح محددة.

---

## 5. سجل الفجوات الموحد غير المكرر

> **قاعدة إزالة التكرار:** جُمعت الملاحظات التي تصف السبب نفسه في بند واحد، مع الاحتفاظ بكل الأدلة ذات الصلة. «مثبت تصميمياً» لا يعني أن حادثة إنتاجية وقعت؛ يعني أن ترتيب/بنية الكود لا تحقق الضمان المطلوب.

### 5.1 P0 — مانعة للإطلاق

#### P0-01 — بوابة اختبار الخادم حمراء ومتكررة — **مثبت**

- `npm test`: 102 اختباراً، 93 نجاحاً، 9 إخفاقات، exit 1؛ تكرر مع concurrency=1.
- الفشل يشمل `api.test.mjs`، `company-scoped-api.test.mjs`، backup-retain، database/migration، وثلاثة restore tests.
- الجذر المباشر لعدة فشل هو `35 !== 34`: الكود يطبق `035_sync_transport` بينما assertions قديمة.
- **الأثر:** لا يمكن اعتماد regression أو restore أو company isolation كدليل أخضر.
- **الإغلاق:** إصلاح السبب المقصود، triage مستقل للفشل غير المعزول، ثم تشغيلين clean-room ناجحين.

#### P0-02 — `SyncEngine` غير موصول بالتطبيق ودورة الحياة — **مثبت**

- التعريف موجود في `app/lib/core/sync/sync_engine.dart:31-39`، لكن `app/lib/app/app.dart` لا ينشئه ولا يربطه بـProvider/lifecycle/connectivity.
- البحث عن `runOnce`/`SyncTransport` لم يثبت استدعاء runtime.
- **الأثر:** قد تبقى العمليات في `pending` بلا push/pull عند startup/resume/reconnect/timer/manual trigger؛ لا دليل أن offline mutation تصل إلى الخادم.
- **الإغلاق:** Dio transport حقيقي، Provider واحد لكل installation، triggers lifecycle/connectivity/manual، وحالة UI ومقاييس.

#### P0-03 — عمليات offline لأنواع يرفضها الخادم — **مثبت**

- الخادم يدعم خمسة أنواع فقط في `sync-domain-applier.ts:15-62`، بينما Flutter يضع `order` و`cart_line` وتغييرات الطلب في outbox.
- checkout offline يعيد `pending_sync` ويضع `order`، وحذف السلة يضع `cart_line`؛ default الخادمي يرفض النوع غير المدعوم.
- **الأثر:** نجاح محلي مضلل أو عملية لا تصبح أثراً تجارياً رسمياً.
- **الإغلاق:** adapter واختبار contract لكل entity فعلي، أو منع العملية قبل الكتابة برسالة pending approval واضحة؛ لا يُعرض commit رسمي قبل acknowledgment خادمي.

#### P0-04 — عدم ذرية mutation/outbox والاسترداد من `sending` — **مثبت تصميمياً/محتمل الأثر**

- `putAndQueue` يكتب الكيان ثم يضيف outbox باستدعاءين منفصلين (`local_entity_store.dart:28-45`).
- بعد `markSyncSending` لا تعيد `pendingSyncOperations` إلا pending/failed، ولا توجد lease/timeout/startup recovery.
- **الأثر:** crash بين العمليتين قد يترك mutation بلا outbox، أو يعلق outbox إلى أجل غير معلوم.
- **الإغلاق:** SQLite transaction واحدة لـput+enqueue، lease/timeout، إعادة sending إلى pending بعد restart، واختبارات kill/fault injection.

### 5.2 P1 — عالية / يجب إغلاقها قبل إطلاق عام

#### P1-01 — عقد الهجرات 035 والاختبارات/metadata غير موحد — **مثبت**

`database.service.ts` يسجل ويطبق 35 migration منها `035_sync_transport`، بينما database/backup/restore tests وfixtures تتوقع 34. يجب تقرير هل 035 جزء من الإصدار، ثم مشاركة قائمة ordered IDs وSHA-256 من مصدر schema واحد في runtime وrestore/tests/metadata.

#### P1-02 — محرك الضرائب/الفاتورة الضريبية غير منفذ — **مثبت**

`012_sales_invoices.ts` يثبت `total=subtotal` ولا tax lines/accounts/rates/effective dates/rounding/credit notes/tax reports. يلزم اعتماد jurisdiction والسياسة أولاً، ثم تنفيذ tax codes/rates وtax lines وtax payable وrounding وحدود extreme rates واختبارات وتقارير.

#### P1-03 — عزل الشركات في مسارات sync والمشتريات غير enforced بالكامل — **مثبت بنيوياً، أثر التسريب/الاستغلال يحتاج اختباراً عدائياً**

- `035_sync_transport` لا يحتوي `company_id` أو FKs مناسبة؛ `pull` يستنتج الشركة من `json_extract(payload_json,'$.companyId')`.
- `sync_push_idempotency` و`sync_conflict_resolutions` لا تفرضان عضوية المستخدم.
- `027_purchase_returns` لا يفرض FK مركب `(company_id, warehouse_id)`؛ receipts/variances تعتمد على علاقات غير مكتملة.
- **الإغلاق:** forward-only migration/backfill، company_id NOT NULL، FKs مركبة وmembership constraints، unique/indexes، واختبارات direct SQL وcross-company adversarial.

#### P1-04 — transaction boundary تفصل domain write عن sync event — **مثبت تصميمياً**

`sync.service.ts:47-50` ينفذ domain apply قبل `BEGIN` في `:61-82` الخاص بـ`sync_events`/idempotency. rollback الثاني لا يتراجع عن domain transaction الأولى.

- **الأثر:** domain mutation ناجحة بلا event أو استجابة خطأ مع تغيير باقٍ.
- **الإغلاق:** transaction handle واحد أو transactional outbox داخل معاملة المجال، مع fault injection وconcurrent retry tests.

#### P1-05 — إنشاء customer/account عبر كل الشركات عند التسجيل — **مثبت**

`009_companies_accounts.ts:154-172` يستخدم `CROSS JOIN` وtrigger لإنشاء customer/account لكل الشركات، بينما التسجيل لا يحدد شركة أو invitation. **الأثر:** تسريب/احتفاظ زائد بالهوية بين المستأجرين. الإغلاق: invitation/company membership، cleanup migration وسياسة retention، واختبار A لا يظهر في B.

#### P1-06 — backup plaintext افتراضياً وغياب إدارة مفاتيح/restore drill — **مثبت جزئياً تشغيلياً**

`BACKUP_ENCRYPTION_KEY_FILE` فارغ في المثال، و`backup-retain.mjs` ينشئ plaintext عند غياب المفتاح؛ `0600` ليس تشفيراً. لا دليل KMS/تدوير/نسخ خارجية/restore drill دوري. يجب جعل AEAD إلزامياً في الإنتاج، KMS/secret manager، key rotation وRPO/RTO موثقين.

#### P1-07 — rate limiting عام غير موجود — **مثبت**

البحث لم يجد limiter عاماً؛ الموجود login throttling فقط. register/refresh/guest/webhook/chat والكتابات بلا limits مستقلة. الإغلاق: WAF/middleware موزع، per IP/account/device، 429 و`Retry-After`، واختبارات تجاوز/ضغط.

#### P1-08 — Flutter/CI لا يثبتان صحة التطبيق الحالي على PR — **مثبت كفجوة دليل**

Flutter/Dart غير موجودين محلياً، وworkflow Flutter يملك `workflow_dispatch` و`push` دون `pull_request`. يلزم runner رسمي، required check وbranch protection، وإثبات PR يكسر test فيفشل.

#### P1-09 — coverage وproduction artifact/provenance غير ملزمة — **مثبت**

Flutter يولد coverage بلا threshold/upload/report، والخادم بلا instrumentation/threshold. artifact upload مشروط، ولا checksum/SBOM/attestation ظاهرة. الإغلاق: thresholds تدريجية، artifacts محفوظة، SHA-256، SBOM وprovenance مرتبطة بالـSHA.

#### P1-10 — supply-chain checks ناقصة — **مثبت**

CI يقتصر على npm audit high؛ لا SAST/secret scanning/dependency review/SBOM موثقة ولا Flutter dependency audit. الإغلاق: أدوات pinned وسياسة failure fixtures وحفظ النتائج.

#### P1-11 — retry/backoff وتصنيف الأخطاء غير موجود — **مثبت**

لا `next_retry_at` أو jitter أو حد محاولات أو dead-letter؛ كل exception يصبح failed ويعاد بلا سياسة. يلزم transient/permanent/auth/conflict، backoff، حد، ومسار إعادة معالجة.

#### P1-12 — conflict resolution/version/ordering غير مكتمل — **مثبت**

resolve يسجل local/remote دون تطبيق القرار؛ version=0/مفقود قد يتجاوز conflict check، ولا unique aggregate version كافٍ؛ pull مرتب بـsequence فقط، والترتيب المحلي بـcreated_at. يلزم policy حسب المجال، منع LWW للقبض/الدفع/المخزون/الطلبات، canonical hash، sequence/aggregate constraints وinbox/cursor.

#### P1-13 — offline/stale وlocale UX غير واضحين — **مثبت**

catalog fallback يخلط cached/authoritative دون banner/وقت مزامنة واضح؛ بعض النصوص عربية صلبة، `description_ar` دائماً، statuses وتواريخ الطلبات خام. الإغلاق: ConnectionStatus/stale banner، locale-aware description، catalog موحد، mapping للحالات وتنسيق dates/currency واختبارات Arabic/English.

#### P1-14 — Flutter UX/accessibility/manual validation غير قابل للتحقق — **غير قابل للتحقق مع نقص تغطية مثبت**

لم يمكن تشغيل analyze/test/build أو اختبار قارئ الشاشة/keyboard/text scale/RTL بصرياً. يلزم حفظ نتائج SHA الحالي واختبار Web/Android على 320/360/600/1024/1440dp، text scale 200%، Arabic/English، offline/timeout/stale/retry وaccessibility.

#### P1-15 — coupling معماري مرتفع يضعف transaction والاختبار — **مثبت**

نحو 22 خدمة تستورد `DatabaseService` مباشرة؛ `AccountingService` 407 سطراً و`CommerceService` 443. الإغلاق: repositories/query modules، UnitOfWork، وفصل use-cases واختبارات domain دون SQLite.

### 5.3 P2 — متوسطة / قبل قبول الجاهزية الكاملة

#### P2-01 — restore لا يقارن exact migration set/checksums الحالية — **مثبت**

`restore-sqlite.mjs` يتحقق من format/regex وintegrity/foreign keys لكنه لا يعيد حساب SHA-256 من runtime ولا يقارن ordered set؛ restore قد يقبل schema history غير متوافقة.

#### P2-02 — legacy AES-CBC مسموح بعد opt-in وسياسة الإنتاج غير قابلة للتحقق — **مثبت كسلوك، غير قابل للتحقق كسياسة**

المسار غير authenticated مع تحذير فقط. الإغلاق: إزالة بعد migration window أو break-glass موثق بتوقيع/manifest وتدقيق مركزي، ورفضه افتراضياً في الإنتاج.

#### P2-03 — sync company filtering بلا index/FK علائقي — **مثبت**

الاعتماد على JSON و`json_extract` بلا company index يضعف الأداء وقابلية التدقيق عند نمو event log. يلزم company_id/index و`EXPLAIN QUERY PLAN`.

#### P2-04 — audit_log غير append-only على مستوى DB — **مثبت بنيوياً**

لا trigger يمنع UPDATE/DELETE في `003_commerce.ts`. يلزم triggers أو writer/hash chain، واختبارات UPDATE/DELETE/restore وretention.

#### P2-05 — دقة rates غير متسقة بين DTO وSQLite — **مثبت بنيوياً، مسار direct DB غير مثبت الاستعمال**

API يفرض safe integer بينما SQLite INTEGER أوسع والتحويل إلى Number قد يفقد bits. يلزم BigInt حتى boundary أو حدود DB متطابقة، extreme/round-trip tests.

#### P2-06 — تقارير المحاسبة والتسويات غير مغطاة بما يكفي — **فجوة تغطية مثبتة، خطأ محدد غير مثبت**

لا golden fixtures كافية لـtrial balance/P&L/balance sheet متعدد العملات/cost centers/fترات وCSV؛ ولا reconciliation رسمية للمخزون/الموردين/العمولات. يلزم fixture مرجعي وfail-closed orphan/variance reconciliation.

#### P2-07 — Flutter repositories والشاشات تحمل مسؤوليات كثيرة — **مثبت**

repositories تخلط HTTP/cache/offline/queue، و`ConnectSettingsScreen` 476 سطراً و12+ controllers. الإغلاق: RemoteDataSource/LocalDataSource/Repository، DTO typed، Notifier/Controller.

#### P2-08 — ازدواج package manager وtypes غير منضبطة — **مثبت**

يوجد `package-lock.json` و`pnpm-lock.yaml`، بينما docs/scripts غير موحدة؛ توجد `any` وcasts/خرائط ديناميكية. اختر npm أو pnpm واحذف الآخر، ووحّد docs/CI/scripts وأضف منع `any` غير المبرر وimport-boundary/complexity checks.

#### P2-09 — اختبارات أجهزة/accessibility/network integration غير ممثلة في CI — **نقص تغطية/غير قابل للتحقق**

الـworkflow الحالي لا يثبت iOS/device/accessibility/network throttling. يجب إضافة ما يلزم حسب threat/product scope أو توثيق الاستثناء صراحة.

#### P2-10 — UX: semantics/empty/error/loading/navigation/forms — **مثبت جزئياً أو محتمل حسب البند**

- بطاقات/صور بلا semantics/alt موحد.
- empty states عامة بلا CTA/clear filters.
- أخطاء الشبكة لا تميز timeout/401/403/409/5xx.
- spinners عامة بلا skeletons/حفظ المحتوى أثناء refresh.
- `/categories` يعرض StoreScreen بلا category حقيقية.
- نموذج العنوان بلا saving guard ومنع double submit.
- الأسهم RTL والـvisual overflow غير مثبتين بصرياً.

يجب إغلاقها باختبارات widget/semantics/screenshot وmanual checklist.

### 5.4 P3 — منخفضة / دين تقني وتشغيلي

#### P3-01 — تحذيرات حجم الملفات والتعقيد — **مثبت**

خمسة تحذيرات بين 400 و499 سطراً: `app_strings.dart` 412، `connect_settings_screen.dart` 476، `accounting.service.ts` 407، `commerce.service.ts` 443، `api.test.mjs` 463. لا يوجد ملف >=500، لكنها إشارة صيانة.

#### P3-02 — توثيق قديم غير مربوط بالـSHA/artifact — **مثبت**

بعض الوثائق تصف 114/114 أو نموذج cache قديم، بينما التشغيل الحالي 93/102 وoutbox موجود. يجب ربط كل حكم بـcommit، command، exit code وartifact log.

#### P3-03 — مراقبة sync/backup/restore غير موثقة — **مثبت كفجوة تشغيلية**

لا دليل على counters للـoutbox، عمر أقدم pending، conflicts، retry، backup failure، disk exhaustion أو restore drill مجدول. أضف metrics/alerts وretention/archival وRPO/RTO.

#### P3-04 — سياسة الفترة ذات اليوم الواحد غير محسومة — **مثبت كقرار منتج/محاسبة مفقود**

`accounting.service.ts:223-224` يرفض `from===to` رغم دعم التحقق لتاريخ يومي؛ يلزم قرار سياسة واختبار boundary.

#### P3-05 — عرض minor units وmetadata غير موحد — **مثبت كفجوة contract**

لا يظهر contract موحد يرفق `currency` و`minorUnit` وformatted decimal في كل التقارير/الفواتير؛ ليس فساداً حسابياً مثبتاً لكنه خطر تفسير، خصوصاً لعملات 3 منازل.

#### P3-06 — health endpoint يكشف معلومات تشغيلية — **مثبت منخفض الأثر**

يكشف أن backend SQLite ووقت الخادم. اجعله داخلياً خلف ACL أو أعد 200/503 بأقل معلومات.

#### P3-07 — تسجيل/مراقبة أمنية تشغيلية ناقصة — **محتمل/غير قابل للتحقق تشغيلياً**

لا دليل على SIEM/alerts لـ429 spikes، refresh reuse، backup failures أو امتلاء القرص. يلزم إثبات staging/production لا استنتاج PASS من المصدر.

#### P3-08 — default API URL تطويري يحتاج fail-closed — **مثبت كخطر إعداد، غير مثبت في production**

`api_client.dart` يضع `http://localhost:3000/v1` افتراضياً. يجب رفض production build أو إلزام `API_BASE_URL` آمن ومتحقق.

---

## 6. مخاطر الأعمال والبيانات حسب المجال

| المجال | الخطر | مستوى الثقة | الأثر المحتمل |
|---|---|---|---|
| المحاسبة | غياب الضرائب/الـtax lines، تقارير متعددة العملات غير مثبتة، rounding/deduction خارج العقد | مثبت/فجوة تغطية | فاتورة غير ضريبية، أرصدة/تقارير غير قابلة للدفاع، تسويات يدوية |
| البيانات/SQLite | migration drift، restore أضعف من runtime، FKs مركبة ناقصة، audit_log قابل للتعديل | مثبت | restore غير متوافق، ربط شركة/مستودع خطأ، ضعف الدليل التاريخي |
| المزامنة | لا runtime wiring، أنواع outbox غير مدعومة، non-atomic outbox، sending عالق، conflict غير مطبق | مثبت/محتمل الأثر | فقد أو تعليق mutation، duplicate/out-of-order، إعلان offline commit مضلل |
| الأمن والخصوصية | customer/account عبر كل الشركات، backup plaintext، rate limit عام مفقود، TLS غير مثبت | مثبت/غير قابل للتحقق | تسريب PII، سرقة backup، DoS/resource abuse، اعتراض بيانات إن غاب edge TLS |
| UX/Flutter | stale غير واضح، لغة مختلطة، accessibility/RTL/manual غير مثبتة، حالات خطأ/فراغ عامة | مثبت/غير قابل للتحقق | قرارات شراء على مخزون قديم، سوء فهم الحالة، عوائق وصول ودعم مرتفع |
| الإصدارات/CI | 9 failures، لا PR gate لـFlutter، coverage/provenance ناقصة، lockfiles/action refs مزدوجة | مثبت | false green، artifact غير قابل للإسناد، دمج كود تطبيق غير مفحوص |

---

## 7. خطة الإغلاق التنفيذية: الأولوية والمالك والمخرج ومعيار القبول

| الأولوية | المالك المقترح | العمل | المخرج المطلوب | معيار القبول القابل للقياس |
|---|---|---|---|---|
| P0 | قائد الخادم + QA | إصلاح 9 فشل، عزل API/company-scoped/backup-retain، وتشغيل clean-room | log محفوظ لكل ملف/commit | `npm ci && npm run lint && npm test` exit 0 في تشغيلين؛ كل tests pass |
| P0 | Schema/DB owner | قرار 035 ومصدر schema واحد وتحديث registry/fixtures/restore/metadata | migration manifest ordered + SHA-256 | registry/runtime/fixtures/restore متطابقة؛ اختبار drift وrerun أخضر |
| P0 | Sync owner + Flutter owner | wiring فعلي للـSyncEngine وDio/Provider/lifecycle/connectivity/manual | SyncTransport runtime + UI state/metrics | startup/resume/reconnect/manual يرسل ويستقبل في artifact؛ pending/conflict/error مرئية |
| P0 | Domain/API owner | adapters للأنواع الفعلية أو منعها صراحة | contract matrix لكل entityType | لا outbox لنوع غير مدعوم؛ checkout يعرض pending approval ولا يدّعي commit |
| P0 | Mobile data owner | transaction put+enqueue وlease/recovery لـsending | migration + recovery worker | kill قبل/بعد كل boundary لا يفقد outbox ولا يترك sending بعد restart |
| P1 | Accounting/Product/Tax | اعتماد jurisdiction والسياسة وتنفيذ tax engine | tax codes/rates/lines/accounts/reports/credit note | golden + boundary tests تثبت net+tax=gross، effective dates وrounding |
| P1 | Security/Privacy + IAM | وقف cross-company materialization، invitation/membership وcleanup | migration تنظيف + access tests | تسجيل A لا يظهر في B؛ direct SQL/API negative tests تفشل بوضوح |
| P1 | DB/Sync owner | company_id وFKs مركبة وunique/indexes وtransactional outbox | forward-only migration/backfill | payload بلا company أو entity متصادم يرفضه DB/authorization؛ fault injection ذرية |
| P1 | Platform/SRE | AEAD backup إلزامي، KMS/rotation، restore drill، RPO/RTO | runbook + encrypted artifact + drill report | plaintext يفشل في production؛ restore integrity/FK/schema checks ناجحة ضمن RTO/RPO |
| P1 | Platform/Security | rate limiting/WAF/headers/TLS/DAST | staging evidence + config | 429 وRetry-After للحدود؛ TLS/HSTS/headers وACL ينجح فحصها |
| P1 | Flutter/CI owner | PR gate وFlutter runner وbranch protection | workflow run/artifacts | analyze/test/web/Android على SHA؛ PR يكسر test يُرفض |
| P1 | DevEx/Supply chain | coverage threshold، upload، SBOM/SHA/attestation، SAST/secret/dependency review | CI reports وrelease manifest | تحت الحد يفشل؛ artifact وSBOM قابلان لإعادة التحقق من SHA |
| P1 | UX/Localization | stale/offline status، locale strings/status/date/currency | catalog + widget tests | Arabic/English لا تختلطان؛ cached/authoritative وlast sync واضحان |
| P2 | Sync/QA | retry/backoff/dead-letter/conflict/order/cursor وtest جهازين | protocol contract + E2E suite | duplicate/hash/out-of-order/crash/reconnect وtwo-device races تمر |
| P2 | Accounting/Reporting | golden reports وreconciliation للمخزون/الموردين/العمولات | fixtures + reconciliation report | trial balance/P&L/BS وCSV متوازنة؛ orphan/variance يفشل مغلقاً |
| P2 | Architecture | repositories/query modules/UnitOfWork وتفكيك الخدمات وFlutter sources | boundary map + refactor | domain tests دون SQLite؛ لا استيراد DB من طبقات ممنوعة |
| P2 | DevEx | حسم npm أو pnpm وإزالة lockfile الآخر وpin actions | docs/CI/scripts موحدة | clean-room dependency graph ثابت؛ lockfile check أخضر |
| P2 | Accessibility/UX | semantics/empty/error/skeletons/categories/saving/RTL arrows | widget/semantics/screenshot pack | checklist 320–1440 وtext scale 200% بلا overflow وkeyboard/screen reader أساسي |
| P3 | Tech leads/Docs/SRE | line limits، توثيق SHA، metrics، health endpoint، minor units، one-day policy | updated docs/runbooks/alerts | لا تقرير بلا SHA/log؛ alerts تجريبية؛ policy decisions موثقة واختبار boundary |

---

## 8. خطة اختبارات ما قبل الإنتاج

### 8.1 بوابة المصدر والخادم

1. بيئة clean-room جديدة: install من lockfile المختار فقط، `npm ci --ignore-scripts --no-audit --no-fund`.
2. `npm run lint`، `npm run build`، ثم `npm test` مع حفظ stdout/stderr وexit code وcommit SHA.
3. تشغيل فاشلي `api.test.mjs` و`company-scoped-api.test.mjs` و`backup-retain` منفردة، ثم suite كاملة متسلسلة وموازية.
4. migration صفر إلى أحدث migration، rerun idempotent، exact ordered manifest وchecksum drift/tamper tests.
5. backup plaintext/encrypted، restore staging، `PRAGMA integrity_check` و`foreign_key_check` وschema compatibility وatomic publish، مع قياس RPO/RTO.
6. SQL direct negative tests: cross-company warehouse/receipt/return/variance، audit UPDATE/DELETE، payload بلا company، membership mismatch.

### 8.2 المحاسبة والبيانات

- Double-entry، periods closed/reopen، reversal، opening balances، multi-currency تاريخي، BigInt extreme values، minor units 0/2/3، round-trip.
- tax-inclusive/exclusive، exemptions، effective dates، line/invoice rounding، credit note، tax payable، tax report.
- golden fixtures لـtrial balance/P&L/balance sheet وCSV، cost centers، JOD/USD، inventory/supplier/commission reconciliation، وعدم تسريب الشركات.
- property tests للتوازن: `debit = credit` و`net + tax = gross` و`report totals` مع fail-closed عند orphan/variance.

### 8.3 المزامنة والعمل دون اتصال

- contract tests لكل entityType فعلي؛ unsupported type مرفوض قبل commit المحلي أو برسالة pending approval.
- push/pull pagination، أكثر من `batchSize*4` عملية معلقة، إثبات عدم الكتابة فوق pending local operation.
- duplicate operationId بنفس hash وبـhash مختلف، canonical hash، concurrent retry، version missing/zero، aggregate sequencing.
- kill أثناء put/enqueue، بعد domain وقبل event، أثناء `sending`، بعد remote apply وقبل cursor؛ restart recovery وlease.
- جهازان: same aggregate race، out-of-order، cursor replay، conflict resolution حسب المجال، auth/cross-company، reconnect/backoff/dead-letter.
- Flutter cold start/offline/reconnect/manual sync وmetrics للـpending/conflict/oldest operation.

### 8.4 Flutter وUX/accessibility

- على runner رسمي مرتبط بالـSHA الحالي: `flutter analyze`، `flutter test --coverage`، `flutter build web --release` وAndroid build؛ حفظ artifacts وLCOV.
- Web/Android يدوياً أو عبر automation: Arabic RTL وEnglish LTR، 320/360/600/1024/1440dp، text scale 200%، keyboard-only، TalkBack/ChromeVox، semantics، contrast، الصور الفاشلة.
- حالات online/offline/stale/cache، timeout/401/403/409/5xx، retry، checkout، عنوان جديد، double-submit، empty/clear filters، `/categories`.
- screenshot/golden tests للاتجاه والأسهم والبطاقات، مع قائمة قبول موقعة وscreenshots مرتبطة بالـSHA.

### 8.5 الأمن وسلسلة الإمداد

- SAST، secret scan، dependency review، npm/Flutter audit، SBOM، action SHA pinning، reproducible clean-room.
- rate-limit/abuse tests مع 429 وRetry-After؛ guest/webhook/chat/register/refresh/write.
- DAST وTLS scan على staging، HSTS/security headers/CORS/ACL وproxy trust، ثم اختبار auth/session/refresh reuse وcross-company negative.
- لا secrets فعلية في Git، ولا logs تحتوي tokens/passwords/PII غير لازم.

---

## 9. خطة الطرح التدريجي والمراقبة والتراجع

### بوابات قبل الطرح

- لا يبدأ الطرح قبل Go decision جديد يوقعه مالكو QA/DB/Security/Accounting/Flutter.
- artifact release إلزامي: Web/APK أو targets المطلوبة، SHA-256، SBOM، attestation، migration manifest وrun IDs.
- backup مشفر حديث قبل migration، restore smoke في staging، وخطة rollback لا تعتمد على downgrade غير آمن للهجرات.

### مراحل الطرح

1. **Staging مع بيانات اصطناعية:** تشغيل كل الاختبارات، restore drill، DAST/TLS، two-device sync، UX checklist.
2. **Canary داخلي/فريق محدود:** 1–5% من traffic أو tenants اصطناعية/موافق عليها، دون بيانات حساسة جديدة؛ تفعيل feature flags للمزامنة/offline والضرائب.
3. **توسعة مراقبة:** 10% ثم 25% ثم 50% ثم 100% فقط بعد نافذة مراقبة مستقلة لكل مرحلة، مع إيقاف تلقائي عند breach.
4. **الطرح الكامل:** بعد استقرار المؤشرات ونجاح reconciliation وbackup/restore verification، مع إبقاء kill switch والنسخة السابقة القابلة للتشغيل.

### مؤشرات المراقبة والعتبات

- API 5xx/4xx، latency، 429 وRetry-After، auth failures وrefresh reuse.
- `pending_count`، عمر أقدم pending، sending timeout، retry/dead-letter، conflict rate، cursor lag، duplicate/idempotency rejects.
- domain-vs-sync event mismatch، orphan journals، inventory/supplier/commission variance، tax reconciliation.
- backup success/age، encryption mode، key rotation، disk usage، restore drill RPO/RTO، integrity/FK failures.
- Flutter crash-free sessions، startup/first content، offline/stale banner actions، checkout pending/failed، localization/accessibility support signals.

### معايير التراجع

تراجع فوري إلى artifact السابق/أوقف feature flag عند: أي فقد أو duplicate غير مفسر؛ cross-company read/write؛ domain mutation بلا sync event؛ tax/report reconciliation variance؛ restore/integrity failure؛ ارتفاع 5xx/429 أو retry/dead-letter فوق threshold؛ crash أو UX blocker حرج؛ أو فشل migration/health smoke.

**إجراء التراجع:** freeze rollout، حفظ logs/events/DB snapshot مشفر، إيقاف الكتابات الحساسة إن لزم، تفعيل adapter/feature flag السابق، restore إلى بيئة معزولة عند الحاجة، reconciliation قبل إعادة الفتح، ثم post-incident review. لا تُحذف pending operations أو sync events يدوياً دون runbook يحافظ على cursor/idempotency.

---

## 10. مصفوفة التتبع: الحكم ← الدليل ← الإجراء ← معيار القبول

| الحكم | الدليل القابل لإعادة الفحص | الحالة | الإجراء/القبول |
|---|---|---|---|
| release gate FAIL | `npm test`: 93/102، 9 failures، exit 1؛ `server/package.json:16` | مثبت | clean-room `npm ci/lint/test` = 0 في تشغيلين |
| migration contract غير متسق | `database.service.ts:24-79,104-123` مقابل `database.test.mjs` و`restore.test.mjs`؛ `35 !== 34` | مثبت | manifest واحد، 035 مقصودة، exact/checksum tests |
| Flutter غير متحقق | `command -v flutter` يفشل؛ analyze/test/build = exit 127؛ `flutter-build.yml` بلا PR | غير قابل للتحقق/فجوة CI مثبتة | runner/PR required checks وartifacts على SHA |
| ضرائب غير منفذة | `012_sales_invoices.ts:9-12,64-73`: total=subtotal؛ لا tax search implementation | مثبت | tax policy/engine/lines/accounts/reports/golden tests |
| sync runtime غير موصول | `sync_engine.dart:31-39` بلا إنشاء في `app.dart`؛ لا `runOnce` خارج التعريف | مثبت | provider/transport/lifecycle/manual + E2E |
| unsupported offline entities | `sync-domain-applier.ts:15-62` مقابل `commerce_repository.dart:137-147,194-199` | مثبت | adapters أو منع صريح وpending approval |
| outbox non-atomic/stuck sending | `local_entity_store.dart:28-45` و`local_database.dart:172-189` | مثبت تصميمياً | transaction + lease/recovery + kill tests |
| sync company isolation ناقص | `035_sync_transport.ts:2-30` بلا company_id/FKs؛ `sync.service.ts:92-99` JSON scope | مثبت بنيوياً/أثر محتمل | company_id/FKs/indexes + adversarial tests |
| domain/event atomicity ناقصة | `sync.service.ts:47-50,61-82`: domain قبل BEGIN event | مثبت تصميمياً | shared UoW/transactional outbox + fault injection |
| cross-company PII materialization | `009_companies_accounts.ts:154-172` CROSS JOIN/trigger؛ registration بلا invitation | مثبت | membership/invitation/cleanup + A→B negative test |
| backup plaintext/legacy | `.env.example:23-25`، `backup-retain.mjs:30-43`، `restore-sqlite.mjs:143-151` | مثبت/سياسة غير قابلة للتحقق | AEAD fail-closed/KMS/rotation/restore drill |
| rate limit عام مفقود | grep لا يجد RateLimit إلا login؛ controllers register/guest/webhook/chat | مثبت | WAF/middleware + 429/Retry-After tests |
| accounting DB invariants ناقصة | `027_purchase_returns.ts:4-12`، receipts/variances | مثبت بنيوياً | composite FKs/triggers/direct SQL tests |
| audit log قابل للتعديل | `003_commerce.ts:50-67` بلا UPDATE/DELETE trigger | مثبت بنيوياً | append-only trigger/hash chain + tests |
| precision/report coverage gap | DTO safe integer مقابل SQLite INTEGER؛ `financial-reporting.service.ts:61-105` بلا suite golden كافية | مثبت كفجوة/الأثر غير مثبت | BigInt/limits + extreme/round-trip/golden reports |
| architecture coupling | نحو 22 خدمة تستورد DB؛ accounting 407 وcommerce 443 سطراً | مثبت | repositories/UnitOfWork/use-case boundaries |
| Flutter repository/UI coupling | catalog/commerce repositories تجمع HTTP/cache/queue؛ Connect screen 476 | مثبت | remote/local split + Notifier/Controller |
| npm/pnpm/types | lockfiles متعددان، docs تستخدم pnpm وscripts npm؛ `as T`/`any` | مثبت | مدير واحد، typed DTOs، no-any/import-boundary |
| UX stale/locale | `catalog_repository.dart` fallback بلا status؛ hard-coded Arabic؛ `description_ar` دائماً؛ raw status/date | مثبت | status banner/locale mapper/date-currency tests |
| UX/accessibility/manual unknown | `flutter` غائب؛ baseline يطلب manual؛ semantics/alt غير موحد | غير قابل للتحقق/نقص تغطية | device/web checklist + screenshots/semantics tests |
| CI false green/provenance | Flutter no PR، coverage بلا threshold/upload، artifact optional، actions @v4/@v2 | مثبت | required gates, coverage, SHA/SBOM/attestation |
| maintenance/documentation debt | five line-limit warnings؛ docs historical 114/114؛ health endpoint | مثبت | refactor/docs SHA/log/health ACL/alerts |

---

## 11. الخلاصة النهائية

المستودع يحتوي على أساس تقني حقيقي: migrations checksummed، قواعد محاسبية أولية قوية، مصادقة وegress جيدة نسبياً، واختبارات UX أساسية. لكن الأدلة الحالية تثبت أن المنتج **ليس جاهزاً للإطلاق العام**: بوابة الخادم حمراء، المزامنة offline غير مكتملة تشغيلية، عزل الشركات والنسخ الاحتياطية والضرائب غير مكتملة، وFlutter/UX الحرج غير مثبت على النسخة الحالية.

**المستوى الحالي: 4.6/10. القرار: No-Go / FAIL.** يعاد التقييم فقط بعد إغلاق P0/P1، حفظ أدلة تشغيلية مرتبطة بالـSHA، واجتياز خطة ما قبل الإنتاج والطرح التدريجي والتراجع أعلاه.
