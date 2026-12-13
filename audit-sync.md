# تقرير تدقيق الجودة المستقل: المزامنة والعمل دون اتصال

- **المستودع:** `/home/ubuntu/audit-project`
- **النطاق:** offline-first، outbox، retries، idempotency، ترتيب الأحداث، التعارضات، فقد البيانات، إعادة الاتصال، واتساق المصدر.
- **تاريخ الفحص:** 2026-10-19
- **النتيجة المختصرة:** **FAIL** — الطبقة الحالية هي تخزين محلي/التقاط pending مع محرك مزامنة قابل للحقن، وليست مسارًا تشغيليًا مكتملًا من الكتابة المحلية إلى المزامنة الآمنة.
- **الدرجة:** **3.0 / 10**

## 1) الحكم التنفيذي

لا يمكن اعتماد الإصدار إذا كان الوعد الوظيفي يتضمن offline-first أو مزامنة تلقائية. توجد أجزاء سليمة ومفيدة: قاعدة SQLite دائمة على native وIndexedDB على Web، جداول محلية للعمليات/التعارضات، بروتوكول خادمي أولي، والتحقق من تكرار `operationId` في الخادم. لكن لا يوجد ربط runtime لمحرك المزامنة بالتطبيق أو دورة حياة الاتصال، ومعظم أنواع العمليات التي يضعها Flutter في outbox مرفوضة في الخادم. لذلك قد يرى المستخدم نجاحًا محليًا أو حالة `pending_sync` دون أن يصبح الأثر التجاري رسميًا أو قابلًا للترحيل.

**بوابة الإصدار: FAIL.** الفجوات P0 أدناه تمنع اعتبار البيانات المحلية قابلة للاعتماد أو اعتبار checkout/العمليات الحساسة متزامنة.

## 2) مقياس الأدلة

- **مثبت:** استنتاج مباشر من كود فعلي أو نتيجة أمر قابل لإعادة التشغيل.
- **محتمل:** سيناريو قابل للحدوث من ترتيب/تصميم الكود، لكن لم يُنفذ اختبار أجهزة أو crash فعلي لإثباته.
- **غير قابل للتحقق:** يتطلب Flutter SDK/أجهزة/بيئة خارجية غير متاحة هنا.

## 3) ما تم فحصه والتحقق منه

| التحقق | النتيجة | الدليل |
|---|---|---|
| TypeScript lint | **ناجح** | الأمر `cd server && npm run lint` خرج بالحالة 0. |
| اختبارات الخادم | **فاشلة** | الأمر `cd server && npm test` خرج بالحالة 1؛ اختبارات `restore.test.mjs` الثلاثة التي تتحقق من عدد migrations تتوقع 34، بينما الكود يعطي 35 بعد إضافة `035_sync_transport`. |
| اختبار Flutter لمحرك المزامنة | **غير قابل للتحقق** | الأمر `cd app && flutter test test/core/sync_engine_test.dart` لم يبدأ لأن البيئة لا تحتوي executable باسم `flutter` (`flutter: command not found`). |
| اختبارات sync خادمية | **غير مثبتة** | لا يوجد ملف `server/test/*sync*`، و`rg` لم يجد اختبارات `SyncService`/`SyncController`/push/pull/conflict. |
| wiring لمحرك المزامنة | **غير موجود في التطبيق** | البحث عن `SyncEngine`/`SyncTransport`/`runOnce` في `app/lib` وجد التعريف في `app/lib/core/sync/sync_engine.dart` فقط، ولا وجد استدعاءً من Provider أو lifecycle أو connectivity. |

## 4) الفجوات المصنفة

### P0 — مانعة للإطلاق

#### P0-1: محرك المزامنة غير موصول بدورة تشغيل التطبيق

- **الحالة:** مثبت.
- **الأثر:** العمليات المحلية قد تبقى في `pending` إلى أجل غير محدد؛ لا يوجد push/pull عند فتح التطبيق أو عودة الاتصال أو timer أو زر مزامنة فعلي. هذا يجعل outbox تخزينًا فقط وليس مزامنة تشغيلية.
- **الأدلة:** `app/lib/core/sync/sync_engine.dart:31-39` يعرّف منسقًا يعتمد على `SyncTransport` injected، بينما `app/lib/app/app.dart:1-170` لا ينشئ `SyncEngine` أو `SyncTransport` ولا يربطه بـ lifecycle. البحث النصي لم يجد أي `runOnce` خارج ملف المحرك.
- **حكم البيانات:** لا يوجد دليل أن عملية offline تصل إلى الخادم في artifact الفعلي.

#### P0-2: قبول محلي لعمليات لا يملك الخادم adapter لها

- **الحالة:** مثبت.
- **الأثر:** checkout والعناوين والسلة وتغييرات حالة الطلب تُسجل محليًا، لكن `SyncDomainApplier` يطبق فقط `inventory_receipt`, `inventory_adjustment`, `payment_receipt`, `supplier_payment`, `purchase_receipt`؛ وأي نوع آخر يُرفض.
- **الأدلة:** `server/src/sync/sync-domain-applier.ts:15-62`، وخاصة `default` في السطر 61. في المقابل checkout ينشئ `order` ويضعه في outbox في `app/lib/features/cart/commerce_repository.dart:137-147`، وتغييرات الحالة تضع `order` في outbox في الأسطر `194-199`.
- **سيناريو مثبت من الكود:** checkout offline يعيد كائنًا بحالة `pending_sync` في السطر 142، ثم يضيف عملية `order` في السطر 143؛ عند وصولها إلى الخادم ستقع في `Unsupported sync domain entity` ما لم يضاف adapter. حذف عناصر السلة في السطر 145 يولد أيضًا `cart_line` غير مدعوم.
- **قرار الإصدار:** لا يجوز عرض هذه العمليات كنجاح تجاري؛ يلزم إما adapter كامل أو منع العملية برسالة صريحة `pending approval/commit`.

#### P0-3: حدود الذرية والاسترداد بعد crash قد تفصل الكيان عن outbox أو تعلق العملية

- **الحالة:** الخطر مثبت من ترتيب التعليمات، وحدوث crash نفسه محتمل وغير مُختبر.
- **الأثر:** `putAndQueue` يكتب الكيان ثم يضيف العملية باستدعاءي SQLite منفصلين؛ crash بينهما يترك mutation محلية بلا outbox. كما أن crash بعد `markSyncSending` يترك العملية في `sending`، و`pendingSyncOperations` لا يعيد إلا `pending` و`failed`.
- **الأدلة:** `app/lib/core/database/local_entity_store.dart:28-45`، و`app/lib/core/database/local_database.dart:172-189`. لا توجد transaction boundary تجمع الكتابة والإدراج، ولا recovery يعيد `sending` القديمة إلى `pending` بlease/timeout.
- **الفقد/التعليق المحتمل:** تغيير يظهر للمستخدم محليًا وقد لا توجد له عملية إرسال، أو عملية إرسال مؤكدة جزئيًا تبقى stuck بعد إغلاق التطبيق.

### P1 — عالية

#### P1-1: لا توجد سياسة retry/backoff أو تصنيف أخطاء

- **الحالة:** مثبت.
- **الأثر:** `attempts` يزيد فقط، لكن لا يوجد `next_retry_at` أو backoff/jitter أو حد محاولات أو distinction بين transient/permanent/conflict. كل استدعاء لاحق يعيد كل `failed` فورًا، وقد يسبب ضغطًا وتكرارًا وفشلًا دائمًا بلا مسار معالجة.
- **الأدلة:** schema/logic في `app/lib/core/database/local_database.dart:44-60,172-209`؛ `SyncEngine` يضع أي exception في `failed` في `app/lib/core/sync/sync_engine.dart:83-90` ثم لا يطبق أي تأخير أو policy.

#### P1-2: حل التعارض يسجل القرار ولا يطبقه

- **الحالة:** مثبت.
- **الأثر:** اختيار `local` أو `remote` لا يغيّر الكيان، ولا يعيد العملية إلى outbox، ولا ينشئ event تسوية. يبقى التعارض دون نتيجة اتساق.
- **الأدلة:** `server/src/sync/sync.service.ts:117-126` يسجل فقط في `sync_conflict_resolutions`. `app/lib/core/sync/sync_engine.dart:57-74,102-113` يسجل conflict ويضع العملية `conflict`، ولا يوجد استدعاء resolve أو adapter لتطبيق القرار. ويتوافق ذلك مع ملاحظة العقد في `docs/sync-transport-api-contract-2026-10-19.md:34-40`.

#### P1-3: version/conflict check يسمح بمرور عملية بلا version موثوق

- **الحالة:** مثبت.
- **الأثر:** الخادم يجعل `requestedVersion = operation.version ?? 0` ولا يرفض التعارض إلا إذا كان `requestedVersion > 0` وقدمًا من latest (`server/src/sync/sync.service.ts:28-45`). العملية ذات version مفقود/صفر تتجاوز فحص التعارض، رغم أن سياسة الخطة تمنع silent last-write-wins للطلبات والمخزون والمحاسبة.
- **الأثر الإضافي المحتمل:** عمليتا جهازين على نفس الكيان قد تحصلان على `latest.version` نفسه قبل الإدراج؛ لا يوجد unique constraint على `(entity_type, entity_id, version)` في `server/src/migrations/035_sync_transport.ts:2-15`. هذا قد ينتج إصدارات متساوية، ويطبق العميل الإصدارات المتساوية لأن `_applyRemote` يستخدم `>=` في `app/lib/core/sync/sync_engine.dart:132-143`.

#### P1-4: ترتيب الأحداث ليس ترتيبًا سببيًا لكل domain

- **الحالة:** مثبت جزئيًا/محتمل في الأثر.
- **الأدلة:** الخادم يرتب pull حسب `sequence` فقط في `server/src/sync/sync.service.ts:89-112`، ولا توجد dependency keys أو aggregate sequence أو تحقق أن عمليات checkout/address/cart أو عمليات inventory المرتبطة تُطبق بترتيب مجال. محليًا الترتيب هو `created_at_ms` فقط (`app/lib/core/database/local_database.dart:172-178`).
- **الأثر:** sequence يضمن ترتيب القراءة فقط، لا يضمن أن عملية تعتمد على عملية أخرى لن تُرسل مبكرًا أو أن عمليتي نفس aggregate لن تتسابقا على version.

#### P1-5: pull/cursor غير transactional مع تطبيق الكيانات

- **الحالة:** محتمل.
- **الأثر:** `_applyRemote` لكل entity ثم حفظ cursor في خطوة لاحقة (`app/lib/core/sync/sync_engine.dart:92-120`). crash بينهما يعيد الحدث في الدورة التالية؛ غالبًا upsert آمن، لكن لا يوجد inbox/event dedup أو transaction تربط التطبيق بالمؤشر. وبالعكس، conflict الناتج من pull يُسجل ثم يُحفظ cursor، ما قد يتجاوز الحدث مستقبلًا دون resolver فعلي.

### P2 — متوسطة

#### P2-1: كشف تعارض pull يعتمد على نافذة محدودة من outbox

- **الحالة:** مثبت.
- **الدليل:** `app/lib/core/sync/sync_engine.dart:97-101` يبحث فقط في `pendingSyncOperations(limit: batchSize * 4)`؛ عملية matching خارج هذه النافذة لا تُكتشف، وقد يطبق remote فوق local pending.

#### P2-2: حذف السلة بعد نجاح online ينشئ outbox إضافيًا

- **الحالة:** مثبت.
- **الدليل:** `commerce_repository.dart:96-103` ينفذ DELETE online ثم يستدعي `local.remove` دائمًا، و`remove` في `local_entity_store.dart:61-77` يضيف عملية delete إلى outbox. النتيجة عملية `cart_line` إضافية حتى بعد نجاح المصدر online، وهي غير مدعومة خادميًا.

#### P2-3: request hash ليس مشتقًا/متحققًا خادميًا من payload

- **الحالة:** مثبت كحد ثقة/سلامة، مع أن إعادة استخدام operationId ببصمة مختلفة تُرفض.
- **الدليل:** `SyncOperationDto` يقبل `requestHash` من العميل في `server/src/sync/sync.dto.ts:4-12`، والخدمة تقارن النص المخزن فقط في `sync.service.ts:18-26` ولا تحسب hash canonical من `operation + entity + payload`. هذا يضع عبء canonicalization على كل عميل ويضعف قابلية كشف payload/hash غير المتطابقين.

#### P2-4: لا يوجد backup/restore أو migration/restart test لقاعدة الجهاز

- **الحالة:** مثبت كفجوة اختبار، وليس ادعاء أن الملف غير دائم.
- **الأدلة:** native يفتح ملفًا دائمًا في `app/lib/core/database/local_database_factory_native.dart:7-12`، وWeb يستخدم IndexedDB في `local_database_factory_web.dart:3-12`؛ لكن `LocalDatabase` ينشئ الجداول بـ`CREATE TABLE IF NOT EXISTS` فقط في `local_database.dart:24-84` ولا يوجد schema version/migration أو crash recovery. اختبار Flutter الموجود (`app/test/core/sync_engine_test.dart:23-46`) يستخدم in-memory SQLite.

### P3 — منخفضة

#### P3-1: انحراف وثائقي ومراقبة تشغيلية غير كافية

- **الحالة:** مثبت.
- **الدليل:** بعض الوثائق القديمة (`docs/flutter-database.md:3-6`, `docs/sqlite-source-of-truth.md:3-5`) تصف cache مؤقتًا بلا outbox، بينما الكود الحالي أضاف جداول sync وملفًا دائمًا. كما لا توجد counters/metrics أو audit view لحجم outbox، عمر أقدم عملية، أو عدد retries/conflicts. الانحراف لا يساوي خلل runtime بحد ذاته لكنه يزيد خطر إعلان جاهزية غير دقيقة.

## 5) تقييم المحور

| البعد | التقييم |
|---|---:|
| offline-first فعلي | 2/10 — fallback/capture موجود، لكن القراءة/الكتابة المحلية ليست مسارًا كاملًا لكل المجالات |
| outbox والذرية | 3/10 — schema وحالات موجودة، بلا transaction موحدة أو crash recovery |
| retries وإعادة الاتصال | 1/10 — لا wiring ولا backoff/lease/trigger |
| idempotency | 5/10 — server operation id وdomain idempotency موجودان للمجالات الخمسة فقط؛ client contracts غير كاملة |
| conflicts/ordering | 2/10 — تسجيل تعارض دون تطبيق حل، وفحص version ضعيف وترتيب غير سببي |
| منع فقد البيانات واتساق المصدر | 3/10 — SQLite دائمة جزئيًا، لكن لا ضمان أن local mutation تصبح authoritative أو لا تُفقد بعد crash |

**الدرجة المجمعة: 3.0/10.**

## 6) خطة الإغلاق التنفيذية المرتبة

1. **إيقاف الإعلان عن offline commit فورًا (P0):** غيّر واجهة المنتج لتعرض بوضوح `pending_sync`/`pending approval` ولا تعرض order/payment/inventory كأثر رسمي قبل acknowledgment من adapter خادمي. امنع المجالات غير المدعومة بدل تركها تفشل صامتًا.
2. **إكمال عقد المجالات (P0):** أضف adapters واختبارات contract لـ`order`, `address`, `cart_line`, `admin_product/category`, `bank_account`, `purchase_operation`, `connect_config` وكل entityType فعلي، أو احذفها من outbox. حدّد لكل نوع سياسة conflict وsource of truth.
3. **ربط SyncEngine بالتطبيق (P0):** أنشئ `SyncTransport` حقيقيًا لـDio، Provider واحدًا لكل installation، وشغّل sync عند startup، resume، عودة الاتصال، timer محدود، وزر يدوي. أضف حالة UI وعدّادات pending/conflict/error.
4. **إصلاح الذرية والاسترداد (P0):** transaction واحدة لـ`put + enqueue`، transaction/inbox عند تطبيق pull، lease مع `sending_at` وtimeout يعيد العمليات العالقة، وstartup recovery للعمليات `sending`. اختبر إغلاق التطبيق داخل كل boundary.
5. **بناء retry policy (P1):** أضف `attempts`, `next_retry_at`, backoff مع jitter، تصنيف transient/permanent/auth/conflict، حدًا للمحاولات ومسار dead-letter قابل لإعادة المعالجة. لا تعاود 4xx الدائمة بلا تغيير.
6. **تقوية idempotency والتزامن الخادمي (P1):** احسب canonical request hash على الخادم، أضف unique/transaction sequencing لإصدارات aggregate، لا تسمح بـversion مجهول في المجالات الحساسة، واربط event recording بالـdomain transaction أو بآلية recovery قابلة للإثبات.
7. **تنفيذ conflict resolution حقيقي (P1):** طبّق local/remote أو اطلب موافقة بشرية بحسب المجال، حدّث local entity وoutbox وsync event، وامنع LWW للقبض والدفع والمخزون والقيود والطلبات كما تنص السياسة.
8. **ضبط cursor والترتيب (P1/P2):** inbox dedup حسب eventId/sequence، cursor monotonic مع replay آمن، dependency/aggregate ordering، وفحص تعارض query مباشر بدل نافذة `batchSize*4`.
9. **اختبارات قبول قابلة لإعادة التشغيل (P0/P1):** server integration tests لـpush/pull/resolve، duplicate same/different hash، two-device race، out-of-order، authorization، cursor pagination، domain failure بعد side effect؛ Flutter tests لـoffline cold start، kill أثناء SQLite transaction، kill أثناء sending، reconnect، retry/backoff، crash بعد remote apply وقبل cursor، وend-to-end لكل نوع مدعوم.
10. **إثبات الدوام والتشغيل (P2):** migrations/version table، تشفير/سياسة احتفاظ وbackup للجهاز إن كانت البيانات شخصية، restore drill، ومقاييس outbox/conflicts/oldest pending. شغّل Flutter analyze/test/build على SDK وأجهزة مدعومة، ثم أعد بوابة الإصدار فقط بعد نجاح الاختبارات.

## 7) الخلاصة

المثبت حاليًا هو وجود **لبنة** للمزامنة، لا نظام مزامنة offline-first جاهز للإطلاق. نجاح TypeScript lint لا يثبت السلوك التشغيلي، وفشل اختبارات الخادم الحالية بسبب توقع migrations قديم، وعدم توفر Flutter يمنع ادعاء نجاح اختبارات العميل. القرار المهني المتحفظ هو **FAIL** إلى أن تُغلق P0 وتُثبت اختبارات الانقطاع/الإعادة/التكرار/التعارض على جهازين ونسخة التطبيق الفعلية.
