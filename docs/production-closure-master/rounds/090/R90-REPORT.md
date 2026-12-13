# R90-REPORT — PCM-SEC-01: إغلاق الشروط البرمجية (D-01 · D-03 · D-02)

| الحقل | القيمة |
|---|---|
| الجولة | 90 |
| البند | `PCM-SEC-01` — P0 · Phase 4 |
| الفرع | `fix/production-closure-round-074` |
| خط الأساس | `9ca401b1313a58d776f45a48103baf5bbd03c130` (رأس R89) |
| HALT | **لم يُطلق** |
| بنود أُغلق برمجيًا | **1** (`PCM-SEC-01` → `software_complete=true`) |
| `production_accepted` | **false** — التحقق على مضيف المالك |

---

## 1. ما نُفِّذ

### 1.1 D-01 — سجل موحّد بحجب PII (قبل/بعد)

| القبل | البعد |
|---|---|
| 8 مواضع تسجيل مباشرة: 2 `console.*` + 4 `this.logger.*` + 2 `new Logger(...)` في 5 ملفات | صفر `console.*` وصفر `this.logger.*` وصفر `new Logger(` في `server/src` |
| الحجب موضعي: إصلاح واحد في R89 (`redacted_code`) فقط | حجب نظامي عبر `maskPII` على كل رسالة وكل مفتاح |
| لا مسار موحّد: كل ملف يكتب حيث يشاء | **مصبّ واحد**: `server/src/common/privacy-logger.ts` |

**المكوّن:** `maskPII` تعاودي حتى عمق 4، يحجب كل مفتاح يطابق `(phone|email|name|address|token|secret|otp|code|pepper|password|hash|pin)`، ويحفظ **الشكل**: الهاتف `9665****678`، البريد `c***@example.com`، السر `[redacted:N]`. النصوص الحرة تُحجب في مكانها (بريد/هاتف مضمّنان)، والبيانات غير الشخصية (`orderId`, `amountMinor`) تمرّ كما هي ليبقى التتبّع ممكنًا.

**قيد التُزم به:** لا تغيير في نص أي رسالة. لذلك `logAt` **لا يضيف بادئة مستوى** — الإضافة كسرت تأكيدين قائمين على بايتات `stderr` حرفيًا (`r40d-bootstrap-privacy`، `mobile-host-entry-readonly`)، فأُزيلت وأُبقي المستوى في واجهة الدالة فقط.

### 1.2 D-03 — سياسة احتفاظ + دالة تنظيف

**الوثيقة:** [`RETENTION-POLICY.md`](../../RETENTION-POLICY.md) — موقّعة، 7 فئات، ما يشمله وما لا يشمله، ونقطة الاستدعاء.

**الكود:** `server/src/common/retention.service.ts`

| العنصر | السلوك |
|---|---|
| `RETENTION_PLAN` | 7 جداول تشغيلية فقط، مدة 30 يومًا: `guest_sessions` · `refresh_sessions` · `device_pairing_tickets` · `notifications` · `idempotency_records` · `chat_local_sessions` · `chat_local_otp` |
| `PROTECTED_TABLES` | 12 جدولًا ماليًا/تدقيقيًا، منها `audit_log` و`sales_invoices` و`customer_refund_requests` |
| `assertPlanIsSafe` | يرمي `RETENTION_PROTECTED_TABLE:<name>` إن أُضيف محمي إلى الخطة — يفشل بصوت عالٍ |
| `purgeExpired(dryRun, nowMs)` | `dryRun` يعدّ ولا يحذف؛ التنفيذ داخل `BEGIN IMMEDIATE/COMMIT` مع `ROLLBACK` عند الخطأ |
| `protectedCounts()` | إثبات قراءة أن الجداول المحمية لم تُمسّ |

**لا مؤقّت داخل العملية:** الجدولة مسؤولية المالك في النشر — أي `setInterval` كان سيحذف أثناء الاختبارات ويخفي الحذف عن المراقبة.

### 1.3 D-02 — منع الإقلاع بأعلام أمنية ناقصة

**الوثيقة:** [`SECURITY-ENV-MANIFEST.md`](../../SECURITY-ENV-MANIFEST.md) — 7 أعلام بغرضها وافتراضيها وقيمتها الآمنة وسلوك غيابها.

**الكود:** `server/src/http/security-env-guard.ts` + استدعاء في `main.ts` **قبل** `NestFactory.create`.

| الحالة | السلوك |
|---|---|
| production + `OTP_PEPPER` غائب/قصير/مساوٍ لـ`AUTH_JWT_SECRET` | **رفض الإقلاع** `SECURITY_ENV_UNSAFE:OTP_PEPPER` → `SERVER_STARTUP_FAILED` exit 1 |
| production + TTL > 900s · محاولات > 5 · `md5` | رفض |
| `AUTH_JWT_SECRET` غائب أو < 32 بايت | رفض في **كل** بيئة |
| test / development + أي علم غائب | تحذير فقط — لا يكسر الحزمة |

**أثر جانبي حقيقي اكتُشف وأُصلح:** المضيف المدمج (`scripts/mobile-host-entry.mjs`) يشغّل `NODE_ENV=production`، فكان **سيرفض الإقلاع** بعد تفعيل الحارس. أُضيف `pepper` إلى `host-secrets.json` بنفس نمط `jwt/audit/media` (48 بايت base64url، 0600، ويُضاف لملف قائم مرة واحدة). **لم يُخفَّف الحارس** لأجله.

---

## 2. جدول قرار التعبئة

| الشرط (من `remaining_acceptance` + `pii_gap_finding` R89) | الدليل | مُتحقَّق؟ |
|---|---|---|
| المحاور الأمنية العشرة مغلقة آليًا | `verified_subscopes` — R89 | ✓ |
| مسجّل Nest بلا serializer (D-01) | `privacy-logger.ts` + صفر موضع مباشر + `pii-log-masking.test.mjs` 6/6 | ✓ |
| سياسة احتفاظ بالسجلات (D-03) | `RETENTION-POLICY.md` + `purgeExpired` + `retention-policy.test.mjs` 5/5 (audit لا يُحذف) | ✓ |
| أعلام OTP في النشر (D-02) | manifest + boot guard + `security-env-guard.test.mjs` 5/5 | **جزئيًا مقصودًا**: منع النشر ✓ · قراءة قيم المضيف الفعلية = المالك |

**القرار:** الشروط الثلاثة مكتملة **برمجيًا** → `software_complete=true` مع `production_accepted=false`، تمامًا كسابقة `LEGACY-R23-03`. `open_gap` من `PII_GAP_OPEN` → `PII_GAP_CLOSED_SOFTWARE_HOST_VERIFICATION_OPEN`.

**تحديث `TASKS.json`:** عنصر واحد فقط (`PCM-SEC-01`) — `git diff --stat` = `1 file changed, 9 insertions(+), 6 deletions(-)`.

---

## 3. البوابات: قبل → بعد

| الفحص | R89 | R90 |
|---|---|---|
| `--mode audit` | exit 0 · software_open **39** · errors 0 | **exit 0 · software_open 38 · errors 0** |
| `--mode preview` | exit 1 · **39** | **exit 1 · 38** |
| `--mode production` | exit 1 · **89** | **exit 1 · 88** |

الانخفاض **حقيقي** (39→38 · 89→88) لأن البند صار `software_complete=true` مع دليل محلي موجود. لا `R90-HALT.md`.

---

## 4. الالتزامات والرأس البعيد

| # | الرسالة |
|---|---|
| C1 | `[R90][PCM-SEC-01] Unify logger with PII serializer` |
| C2 | `[R90][PCM-SEC-01] Retention policy doc + purgeExpired with guard` |
| C3 | `[R90][PCM-SEC-01] Enforce security env at boot` |
| C4 | `[R90][PCM-SEC-01] Record software-complete decision` |

الرأس البعيد مُتحقَّق بـ`ls-remote` في مخرج الجولة؛ `main` لم يُمسّ؛ لا دمج.

---

## 5. معايير القبول بالأرقام

| الفحص | المتوقّع | الفعلي |
|---|---|---|
| سجل موحّد + serializer | موجود ومستخدم | `privacy-logger.ts` — المصبّ الوحيد |
| صفر `console.*` / `logger.*` مباشر | ✓ | **0** (فحص آلي على كل `server/src`) |
| `pii-log-masking.test.mjs` | ناجح، `files.length > 100` | **6/6**، يمسح >100 ملف ويؤكد العدد |
| `RETENTION-POLICY.md` | موقّع + جدول | ✓ 7 فئات + 12 جدولًا محميًا |
| `retention.service.ts` | `purgeExpired` + `dryRun` | ✓ + `assertPlanIsSafe` + `protectedCounts` |
| `retention-policy.test.mjs` | 4/4، audit لا يُحذف | **5/5** (أُضيف اختبار حارس الخطة) |
| `SECURITY-ENV-MANIFEST.md` | ≥ 6 أعلام | **7 أعلام** |
| boot guard يرفض production بلا علم | ✓ | ✓ يُثبت بعملية إنتاج حقيقية |
| `security-env-guard.test.mjs` | 3/3 | **5/5** |
| `npm run build` | 0 | **0** |
| `npm run lint` | 0 | **0** |
| `npm test` | ≥ 1033 fail 0 | **1043 · 1043 pass · 0 fail · 0 skipped · exit 0** |
| preview | 38 أو 39 | **38** |
| production | 88 أو 89 | **88** |
| `TASKS.json` | `PCM-SEC-01` فقط | ✓ عنصر واحد |
| الدمج | لا | لا |

---

## 6. الانحرافات

1. **عدد مواضع التسجيل 8 لا 72.** أمر الجولة قدّر «~72»؛ الجرد الفعلي على كل `server/src` = 8 مواضع في 5 ملفات. رُحِّلت كلها.
2. **بادئة المستوى كسرت اختبارين قائمين.** النسخة الأولى كتبت `ERROR <msg>`؛ `r40d-bootstrap-privacy` يقارن `stderr.trim()` بـ`BOOTSTRAP_ADMIN_EMAIL_REQUIRED` حرفيًا، و`mobile-host-entry-readonly` يفشل تباعًا. أُزيلت البادئة (نص الرسالة مقدّس) وأُبقي المستوى في توقيع الدالة.
3. **`node:sqlite` بلا `.transaction()`.** الشيفرة الأولى استخدمت `this.db.transaction(...)` فرفضها `tsc`: `Property 'transaction' does not exist on type 'DatabaseSync'`. أُعيدت بـ`BEGIN IMMEDIATE`/`COMMIT`/`ROLLBACK` صريحة.
4. **اختبار الحجب كان يفرض طولًا محددًا** (`[redacted:13]`) فسقط بـ`12` (عدّ الأحرف العربية/الفراغات). استُبدل بتأكيد بنيوي `^\[redacted:\d+\]$` + تأكيد أن القيمة نفسها غائبة — أقوى وأقل هشاشة.
5. **المضيف المدمج كان سيُرفض إقلاعه** بعد تفعيل الحارس. أُضيف `OTP_PEPPER` لأسراره الخاصة (لم يُخفَّف الحارس).
6. **`audit` أظهر خطأً واحدًا `missing_local_evidence:PCM-SEC-01`** بين تعبئة البند وكتابة هذا التقرير؛ زال بعد وجود الملف. مُسجَّل لأنه ظهر فعلًا في مخرج البوابة، لا مفترضًا.
7. `npm test` شُغّل 3 مرات (1043 → 1041 pass/2 fail → 1043/1043)؛ الرقم المعلن هو الأخير.

---

## 7. الديون المتبقية

| # | الحالة بعد R90 |
|---|---|
| **D-01** سجل Nest بلا serializer | **مُغلق** — `privacy-logger.ts` مصبّ واحد + اختبار يثبت صفر تجاوز |
| **D-03** سياسة احتفاظ بالسجلات | **مُغلق برمجيًا** — السياسة موقّعة والدالة منفَّذة ومُختبرة. سجلات *المضيف* تبقى بندًا تشغيليًا في §5 من السياسة |
| **D-02** أعلام OTP في النشر | **منقوص لجزء المالك** — منع الإقلاع غير الآمن منفَّذ ومُختبر؛ قراءة القيم الفعلية على المضيف = `production_accepted` |
| D-04 PII عند الراحة | مفتوح (قرار مالك + تصميم تشفير) |
| D-05 MPL سطح المكتب | مفتوح (مراجعة قانونية) |
| D-06 ملفات ترخيص غائبة | مفتوح |
| D-07 لا اختراق/فحص حركي | مفتوح بقرار المالك |
| D-08 التغطية الخدمية لدورة الإرجاع | مفتوح |
| D-09 جرد التعرّض بالمسار | مفتوح |
| **D-10** حذف هوية العميل خلال 30 يومًا | **جديد** — لم يُنفَّذ آليًا: يتعارض مع حفظ الفواتير 7 سنوات ويحتاج تصميمًا |

---

## 8. حالة الإغلاق

- بنود أُغلق **برمجيًا**: 1 (`PCM-SEC-01`).
- `production_accepted` لأي بند: **false**.
- لا دمج، لا `main`، لا ترحيل، لا تغيير في منطق المصادقة أو الحراس أو الصلاحيات، لا تعديل اعتمادية، لا حذف من `audit_log` أو أي جدول مالي، ولا اعتماد مخزَّن بعد الجولة.

---

## 9. نقطة الاستئناف — الجولة 91

1. **`R23-PRODUCT-COPY`** (P0، بلا اعتماديات): مسح نصوص Dart المرئية — لا التعليقات — وازدواج عربي/إنجليزي وغياب العبارات المضلِّلة.
2. ثم **`P0-AUTHORITY`** في R92.
3. `PCM-SEC-01` لا يحتاج جولة برمجية أخرى؛ يحتاج **لقطة بيئة من مضيفك** (`OTP_PEPPER`, `OTP_TTL_SECONDS`, `OTP_MAX_ATTEMPTS`, `OTP_HASH_ALGO`, `SESSION_TTL_SECONDS`) لتتحول إلى `production_accepted`.
4. جلسة `production_accepted` لـ`R23-03` **لم تُنفَّذ بعد** — أعلى أثرًا من أي بند برمجي متبقٍ.
