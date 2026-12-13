# تقرير مراجعة الأمن والخصوصية

**النطاق:** محور الأمن والخصوصية فقط: المصادقة، الجلسات، الصلاحيات، عزل الشركة، الحقن، التسريب، الأسرار، النسخ الاحتياطية، واجهات API، وOWASP.

**المستودع المفحوص:** `/home/ubuntu/audit-project`

**تاريخ الفحص:** 2026-10-19

**النتيجة:** **5.0 / 10**

**بوابة الإصدار:** **FAIL** — توجد فجوات P1 مثبتة تمس خصوصية عزل الشركات وحماية النسخ الاحتياطية، كما أن مجموعة الاختبارات الكاملة لا تمر (93 نجاحاً و9 إخفاقات من 102). لا أوصي بإطلاق إنتاجي قبل إغلاق P1 وإعادة تشغيل الاختبارات والاختبارات السلبية.

> لم أعدّل كود الإنتاج. كل النتائج أدناه مبنية على الملفات الفعلية، أوامر الفحص، ونتائج التشغيل المذكورة صراحة.

---

## 1. ملخص تنفيذي

### نقاط قوية مثبتة

- التوكنات access موقعة بـ HMAC-SHA256، وتتحقق الشيفرة من `alg` و`typ` و`exp` و`iat` و`iss` و`aud` ومن وجود جلسة refresh فعالة؛ الدليل `server/src/auth/auth.service.ts:144-165`.
- refresh tokens عشوائية، مخزنة كـ HMAC hash، وتدوّر مع اكتشاف إعادة الاستخدام وإبطال عائلة الجلسة؛ الدليل `server/src/auth/auth.service.ts:57-94`.
- كلمات المرور تستخدم `scrypt` مع salt عشوائي و`timingSafeEqual`؛ الدليل `server/src/auth/auth.service.ts:185-196`.
- الاستعلامات الحساسة تستخدم placeholders، ولم يظهر في الفحص مسار SQL يضم قيمة مستخدم مباشرة في النص. فحص `rg` للاستعلامات و`npm audit --omit=dev --audit-level=high` أعاد `found 0 vulnerabilities`.
- `ValidationPipe` مفعّل مع `whitelist: true` وحد جسم Fastify هو 1 MiB؛ الدليل `server/src/main.ts:15-23` واختبار `server/test/api.test.mjs:455-462`.
- صلاحيات الشركة في معظم الخدمات مركزية عبر `assertCompanyPermission`، ومسارات الحسابات/التجارة/المخزون/المشتريات تختبر الشركة والكيان التابع لها؛ مثال `server/src/accounting/accounting.service.ts` و`server/src/purchasing/purchase-order.service.ts:13-24`.
- حماية الخروج الخارجي جيدة نسبياً: HTTPS، رفض credentials، allowlist، DNS pinning، منع العناوين الخاصة، حدود الطلب/الاستجابة وعدم اتباع redirect تلقائياً؛ الدليل `server/src/security/egress-policy.ts:180-240` واختبارات `server/test/egress-policy.test.mjs`.
- webhook الخاص بـ WhatsApp يتحقق من `sha256` عبر HMAC قبل المعالجة؛ الدليل `server/src/connect/alaber-connect.service.ts:242-255`.
- لا توجد أسرار فعلية متعقبة في Git وفق فحص أسماء الملفات و`git grep`؛ ظهرت فقط قيم placeholder في `.env.example`.

### ما يمنع الإطلاق

1. التسجيل العام ينشئ سجل عميل وحساب ذمم للمستخدم في **كل الشركات**، حتى دون أن تكون للمستخدم عضوية أو موافقة في تلك الشركات. هذا خرق خصوصية وعزل بيانات متعدد المستأجرين.
2. النسخ الاحتياطية غير مشفّرة افتراضياً؛ التشفير اختياري فقط، مع غياب KMS/تدوير مفاتيح/نسخ خارجية مجدولة موثقة.
3. لا يوجد rate limiting عام للتسجيل أو refresh أو نقاط الضيف أو webhook أو chat؛ الموجود throttling مخصص لمحاولات login فقط.
4. مجموعة الاختبارات الكاملة تفشل بسبب عدم تطابق migrations الحالي (35) مع توقع الاختبارات (34)، ويتضمن الفشل `company-scoped-api.test.mjs`. السبب الأمني الدقيق لفشل اختبار company-scoped يحتاج triage مستقل ولا يجوز اعتباره نجاحاً.

---

## 2. سجل الفجوات المصنّف

### P1-SEC-01 — إنشاء هوية مالية/عميل عبر جميع الشركات (مثبت)

**الأثر:** كشف البريد والهاتف والاسم لمشغلي شركات لا علاقة للمستخدم بها، وتوسيع سطح البيانات الشخصية عبر المستأجرين. كما ينشئ سجلات حسابات ذمم غير مطلوبة. هذا يضعف company scoping ويفشل مبدأ أقل صلاحية وتقليل البيانات.

**الأدلة:**

- التسجيل مفتوح ويجعل المستخدم `active` ويصدر له جلسة فوراً: `server/src/auth/auth.service.ts:15-31`.
- الهجرة تنشئ accounts للمستخدم عبر `users CROSS JOIN companies`: `server/src/migrations/009_companies_accounts.ts:154-158`.
- trigger ينشئ account وcustomer للمستخدم في كل شركة عند كل INSERT على users: `server/src/migrations/009_companies_accounts.ts:163-172`.
- لا يوجد في التسجيل إنشاء عضوية شركة مقابلة لهذا الإنشاء؛ مسار التسجيل نفسه لا يحدد شركة أو invitation: `server/src/auth/auth.controller.ts:13-17`.

**الحكم:** مثبت، وليس مجرد احتمال. حتى لو كانت endpoints محمية بصلاحية الشركة، فإن customer directory سيضم سجلات لمستخدمين لم يختاروا الشركة، وهذا تسريب/احتفاظ زائد قابل للظهور لموظفي الشركة.

**الإجراء:** أوقف cross join/trigger العام. أنشئ customer/account فقط بعد دعوة أو onboarding موثق داخل `companyId` وبعد إثبات العضوية، أو افصل هوية المستخدم العالمية عن ملف العميل tenant-scoped. أضف migration تنظيفاً وسجلات تدقيق، واختباراً يثبت أن التسجيل في A لا يظهر في قائمة عملاء B.

---

### P1-SEC-02 — النسخ الاحتياطية plaintext افتراضياً (مثبت)

**الأثر:** قاعدة SQLite تشمل بيانات هوية واتصالات وبيانات مالية وفواتير. إذا شُرقت ملفات النسخ أو قُرئ دليل backup، تكون البيانات مكشوفة؛ صلاحية `0600` تقلل الخطر ولا تعوض تشفير البيانات at rest أو إدارة مفاتيح سليمة.

**الأدلة:**

- `.env.example:23-25` يترك `BACKUP_ENCRYPTION_KEY_FILE=` فارغاً.
- `server/scripts/backup-retain.mjs:30-43` ينشئ نسخة plaintext عندما لا يوجد `keyFile`، ويكتفي بـ `chmod 0600`.
- الوثيقة نفسها تقر بعدم وجود جدولة نسخ خارجية أو KMS/تدوير مفاتيح أو restore drill: `docs/phase1-restore-report-2026-10-17.md:56-63`.
- مسار الاستعادة يقبل legacy AES-CBC مع تحذير فقط: `server/scripts/restore-sqlite.mjs:143-151`؛ الاختبار يثبت أن هذا مسار توافق legacy لا تشفيراً موثقاً حديثاً.

**الحكم:** مثبت بالنسبة للـ default والضمان التشغيلي المفقود. لا يمكن إثبات إعداد الإنتاج من المستودع.

**الإجراء:** اجعل الإنشاء يفشل مغلقاً إذا لم يوجد مفتاح تشفير مُدار، استخدم AEAD حديثاً فقط للنسخ الجديدة، خزّن المفتاح خارج المضيف عبر KMS/secret manager، دوّر المفاتيح، امنع legacy إلا بأمر break-glass مسجل، وشغّل restore drill على staging مع RPO/RTO ومراقبة فشل/امتلاء القرص.

---

### P1-SEC-03 — حماية موارد API غير مكتملة (rate limit عام مفقود) (مثبت)

**الأثر:** استنزاف CPU/SQLite/القرص، إنشاء حسابات وجلسات بكميات كبيرة، إساءة استخدام guest sessions وwebhook وassistant chat، واحتمال تحويل refresh/register إلى DoS. هذا يطابق OWASP API4:2023 Unrestricted Resource Consumption.

**الأدلة:**

- البحث عن `RateLimit|rateLimit|thrott|@Throttle|429` في `server/src` لم يجد rate limiter عاماً.
- الموجود فقط throttling مخصص لمحاولات login: `server/src/auth/auth.service.ts:38-53` و`server/src/migrations/006_login_throttling.ts`.
- endpoints العامة/الحساسة غير محمية بمحدد مستقل: `server/src/auth/auth.controller.ts:13-20`، و`server/src/connect/alaber-connect.controller.ts:19-26` للـ webhook/chat، ومسارات guest في `server/src/commerce/guest.controller.ts`.
- يوجد حد حجم body فقط، وليس حد معدل أو حد عمليات/جلسات لكل IP/user/device: `server/src/main.ts:16-23`.

**الحكم:** مثبت كغياب في الشيفرة. الشدة P1 لأن نقاطاً كثيرة تكتب إلى SQLite أو تستدعي مزوداً خارجياً.

**الإجراء:** أضف rate limits موزعة أو reverse-proxy/WAF قبل التطبيق، مع مفاتيح IP+account/device، limits منفصلة لـ register/login/refresh/guest/webhook/chat، backoff و429 و`Retry-After`، وحدود يومية للإنشاء والرسائل، واختبارات ضغط/تجاوز سلبية.

---

### P1-SEC-04 — طبقة النقل وhardening الإنتاجي غير مثبتة (محتمل/غير قابل للتحقق)

**الأثر المحتمل:** إذا عُرض التطبيق مباشرة على الشبكة، يمكن اعتراض bearer tokens والبيانات. كما لا يظهر في تهيئة التطبيق TLS termination أو HSTS أو security headers؛ قد تكون هذه مسؤولية reverse proxy خارج المستودع، لذلك لا أصنفها كخلل مثبت في deployment.

**الأدلة:**

- التطبيق يستمع على كل الواجهات: `server/src/main.ts:25-26` (`app.listen(port, '0.0.0.0')`).
- إعداد HTTP داخل التطبيق يحدد body limit وCORS فقط، ولا يثبت TLS/headers: `server/src/http/security-config.ts:4-15`.
- وثيقة الإغلاق تقول إن TLS/LAN/API base خارج نطاق البيئة الحالية: `docs/phase1-restore-report-2026-10-17.md:60-63`.

**الحكم:** غير قابل للتحقق من المستودع؛ يلزم فحص staging/production فعلي. لا يجوز تحويل هذا إلى PASS بالاعتماد على وجود proxy مفترض.

**الإجراء:** وثّق نقطة TLS termination، الشهادات والتدوير، HSTS، منع HTTP، proxy trust مضبوطاً، security headers وnetwork ACL، ثم نفذ TLS scan وDAST على staging.

---

### P2-SEC-05 — تسجيل ذاتي active دون تحقق بريد/دعوة أو MFA (مثبت كسياسة، أثر الصلاحية محدود)

**الأثر:** حسابات وهمية/انتحال عناوين البريد، زيادة spam، وضعف assurance للهوية. لا يظهر من الشيفرة أن التسجيل يمنح role إداري، لذا لا أعدّه تصعيد صلاحيات مثبتاً.

**الأدلة:**

- `RegisterDto` يطلب email/password/displayName فقط: `server/src/auth/auth.dto.ts:3-8`.
- التسجيل يكتب `status='active'` ويصدر tokens فوراً: `server/src/auth/auth.service.ts:21-31`.
- البحث في `server/src` لا يظهر MFA أو email verification أو password reset flow.

**الإجراء:** ابدأ بحالة pending، تحقق البريد/الهاتف عند الحاجة، اربط onboarding بدعوة شركة، أضف MFA للحسابات الإدارية، وسياسة استرداد كلمة مرور مقاومة للتعداد.

---

### P2-SEC-06 — legacy AES-CBC في مسار restore (مثبت كمسار توافق، مخفف بالتشغيل)

**الأثر:** CBC غير الموثق/غير authenticated لا يحمي سلامة النسخة من العبث. الاستعادة قد تقبل artifact تاريخياً إذا تم اختيار مسار التوافق، ما يضعف chain of custody.

**الأدلة:** `server/scripts/restore-sqlite.mjs:143-151` يحذر من `legacy AES-CBC backup has no authenticated encryption`؛ اختبار `server/test/restore.test.mjs:111-140` يغطي explicit opt-in.

**الإجراء:** احذف المسار بعد مهلة ترحيل معلنة، أو اربطه بتوقيع منفصل/manifest موثق وموافقة break-glass، وارفضه افتراضياً في كل بيئة إنتاج.

---

### P2-SEC-07 — فشل الاختبارات يضعف دليل بوابة الصلاحيات والنسخ (مثبت كحالة تحقق؛ السبب الأمني غير محسوم)

**النتيجة:** تشغيل `npm test -- --runInBand` ثم `npm test` أعاد **102 tests، 93 pass، 9 fail**. الإخفاقات تشمل `test/company-scoped-api.test.mjs`، اختبارات migrations، وثلاثة restore tests؛ الرسالة المتكررة في restore/migration هي `expected 34, actual 35`.

**الحكم:** هذا لا يثبت وجود IDOR بعينه، لكنه يمنع اعتبار authorization/restore regression suite ناجحة. السبب التفصيلي لفشل company-scoped-api غير قابل للتحقق من الملخص وحده ويحتاج إعادة تشغيل منفصلة مع output كامل.

**الإجراء:** أصلح/حدّث عقد migrations أو الاختبارات بشكل متسق، أعد تشغيل الاختبار الفاشل منفرداً، احفظ artifact للنتيجة، وأضف negative tests صريحة لـ cross-company read/write وmerchantId وsync pull.

---

### P3-SEC-08 — health endpoint يكشف معلومات تشغيلية بسيطة (مثبت، أثر منخفض)

**الأثر:** يكشف أن الخدمة تعمل وأن backend هو SQLite ووقت الخادم دون مصادقة.

**الدليل:** `server/src/health.controller.ts:1-18`.

**الإجراء:** أبقِ endpoint داخلياً خلف network ACL، أو أعد أقل معلومة لازمة (`200/503`) ولا تكشف نوع قاعدة البيانات في endpoint عام.

---

## 3. فحص المصادقة والجلسات والصلاحيات

- **JWT/session:** التوقيع والتحقق والانتهاء وissuer/audience وربط الجلسة مثبتة جيداً (`auth.service.ts:144-165`). لا يوجد algorithm confusion ظاهر.
- **Refresh rotation:** موجود مع reuse detection وإبطال family (`auth.service.ts:57-94`). مدة refresh الحالية 30 يوماً (`auth.service.ts:217-220`)، ولا يظهر idle timeout أو device management أكثر من family؛ راجع ذلك كقرار مخاطر/UX.
- **Logout/session revocation:** revoke مقيد بـ `user_id` وfamily (`auth.service.ts:126-141`). logout token-based غير مصادق لكنه لا يستطيع إلغاء جلسة غير حامل token نفسه؛ يظل endpoint بحاجة rate limit وتدقيق abuse.
- **Company permissions:** `assertCompanyPermission` يربط user/company/role/permission، وConnect يستخدم `companies:manage` (`server/src/connect/alaber-connect.service.ts:15-24`). هذا جيد للمسارات التي تستدعيه، لكن لا يصلح أثر إنشاء customer العالمي المذكور في P1-SEC-01.
- **IDOR:** لم يثبت مسار قراءة عابر للشركة في الفحص الساكن؛ الخدمات الحساسة غالباً تضيف `company_id=?`. لكن فشل `company-scoped-api.test.mjs` يمنع إغلاق هذا البند بلا إعادة تشغيل وتفسير.

## 4. الحقن والتسريب والأسرار

- **SQL injection:** لم أجد concatenation لمدخلات HTTP داخل SQL؛ الاستعلامات التي راجعتها parameterized. توجد `db.exec` ثابتة للمعاملات/PRAGMA، وليست مدخلات مستخدم. النتيجة ليست بديلاً عن SAST كامل.
- **SSRF:** طبقة `egress-policy` تمنع HTTP الخاص/localhost والcredentials وتثبت DNS وتحد الأحجام؛ الاختبارات 72-80 و`server/src/security/egress-policy.ts:180-240` تدعم ذلك.
- **Secret handling:** tokens الخارجية تُشفّر قبل التخزين في Connect (`server/src/connect/alaber-connect.service.ts:72-100`)، ولا يعيد status access token نفسه (`:54-69`). لا توجد أسرار فعلية متعقبة حسب `git grep` وفحص أسماء الملفات. يبقى خطر operational إذا امتلأت بيئة الإنتاج بقيم `.env.example` placeholder.
- **PII/logs:** لم يظهر `password_hash` أو bearer token في logger؛ لكن إنشاء customer عبر جميع الشركات هو تسريب بيانات منطقي لا log leak.
- **CSV/formula injection:** يوجد اختبار مخصص `server/test/csv-export.test.mjs`، ونتيجة الاختبار قالت إن formula-like strings تُحيد؛ لا أعدها فجوة مثبتة.

## 5. خريطة OWASP المختصرة

| مجال OWASP | الحكم |
|---|---|
| A01 Broken Access Control | **P1** بسبب cross-company customer/account materialization؛ مسارات الخدمة نفسها جيدة نسبياً وتحتاج تأكيداً باختبار الشركة الفاشل. |
| A02 Cryptographic Failures | **P1** للنسخ plaintext الافتراضية؛ JWT/password/external-token handling جيدة نسبياً. |
| A03 Injection | لا فجوة مثبتة؛ parameterized SQL وegress policy جيدان. |
| A04 Insecure Design | **P1/P2**: التسجيل العالمي، backup بدون policy إلزامية، وعدم وجود rate limit عام. |
| A05 Security Misconfiguration | **P1 محتمل**: TLS/headers/edge controls غير مثبتة؛ **P3** health leakage. |
| A07 Identification/Auth Failures | **P2**: لا MFA/email verification ظاهر؛ session rotation جيدة. |
| A09 Logging/Monitoring | **P2 محتمل**: لا دليل على تنبيهات rate-limit/backup failure أو SIEM؛ يحتاج تحقق تشغيلي. |
| A10 SSRF | لا فجوة مثبتة في المسار المفحوص؛ egress policy دفاع قوي. |
| OWASP API4/API6 | **P1**: resource consumption/rate limit عام مفقود؛ لا دليل على unrestricted mass assignment بسبب whitelist. |

## 6. خطة إغلاق تنفيذية مرتبة

1. **قبل أي إطلاق (P1):** أوقف إنشاء customer/account عبر كل الشركات، نفّذ نموذج invitation/company membership، ونظّف السجلات المولدة زائداً وفق سياسة retention ومراجعة الخصوصية.
2. **قبل أي إطلاق (P1):** اجعل النسخ مشفرة AEAD إلزامياً؛ امنع plaintext في production، أدخل KMS/secret manager وتدوير مفاتيح، وطبّق retention خارج المضيف مع restore drill موثق.
3. **قبل أي إطلاق (P1):** ضع rate limiting/WAF أو middleware موزعاً على register/login/refresh/logout/guest/webhook/chat وعمليات الكتابة، مع 429/Retry-After وlimits per IP/account/device.
4. **قبل أي إطلاق (P1 محتمل):** اثبت TLS termination وHSTS وsecurity headers وACL في staging، ثم نفذ DAST/TLS scan. إذا كان التطبيق مكشوفاً مباشرة على `0.0.0.0` بدون TLS فالإطلاق FAIL مستقل.
5. **بوابة الاختبارات:** أصلح mismatch migrations (35 مقابل 34) أو حدّث contract بشكل مقصود، ثم مرر 102/102. أعد `company-scoped-api.test.mjs` منفرداً مع negative cross-company cases، ولا تقبل نتيجة جزئية.
6. **P2:** أضف email verification/password reset/MFA للإداريين، وسياسة انتهاء/idle timeout للجلسات حسب threat model.
7. **P2:** أغلق legacy AES-CBC بعد migration window أو اشترط manifest/signature وموافقة break-glass وتدقيقاً مركزياً.
8. **P3/تشغيلي:** قلل معلومات health العامة، وأضف monitoring لتنبيهات backup failures، disk exhaustion، refresh reuse، و429 spikes.
9. **إثبات الإغلاق:** سلّم نتائج الاختبارات، تقرير staging DAST/TLS، سجل restore drill، data-flow/retention review، وفحص secrets/SCA محدثاً؛ النجاح المحلي وحده لا يثبت سلامة production.

## 7. أوامر التحقق المنفذة

- `rg` على auth/session/permission/company/sql/secret/backup/cors/CSRF/helmet؛ تمت مراجعة الملفات الناتجة يدوياً.
- `npm audit --omit=dev --audit-level=high` داخل `server/` → `found 0 vulnerabilities`.
- `npm test -- --runInBand` داخل `server/` → فشل بسبب 9 من 102؛ النتيجة النهائية 93 pass / 9 fail، مع `expected 34, actual 35` في migrations/restore وfailure في `company-scoped-api.test.mjs`.
- فحص Git للأسرار المتعقبة (`git grep` لأنماط private key/API key/password/secret) → لا أسرار فعلية؛ توجد placeholders فقط.
- محاولة `flutter pub outdated` → Flutter غير مثبت في بيئة الفحص؛ لم أدّع اختبار العميل أو تخزينه المحلي.

## القرار النهائي

**FAIL.** توجد ضوابط جيدة في التوقيع، تدوير الجلسات، الصلاحيات المركزية، SQL parameterization وegress policy، لكن الخصوصية متعددة الشركات والنسخ الاحتياطية وresource-abuse controls تحتوي فجوات P1 مثبتة. لا يتحول القرار إلى CONDITIONAL إلا بعد إغلاق البنود 1–5 وإرفاق أدلة staging قابلة لإعادة الإنتاج.
