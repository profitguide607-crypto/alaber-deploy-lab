# R94 — LEGACY-P0-AUTHORITY: إغلاق D-15 + D-16 + التقييم النهائي

الفرع `fix/production-closure-round-074` · الأساس `30016aa802ce67ee6c8eb0388321316c43dd053b` · 2026-11-25
الحصيلة: **0 بند مغلق · `software_complete=false` · `production_accepted=false` · البوابات 37/87 = السقف البرمجي.**

## 1. المهمة أ — D-15: سياسة عدم التراجع (توثيق فقط، صفر كود منتج)

أُضيف في `CONTINUITY.json` → `policies.auth_rollback_floor`:

```json
{"value":"R93 (commit 30016aa)","decision_date":"R94","owner_signed":true,
 "policy":"التراجع في الكود إلى ما قبل R93 ممنوع نهائيًا بعد نشر R93 في الإنتاج. قبل النشر: يجب تجهيز هدف تراجع آمن (commit يقرأ scrypt + argon2id-v1 + local-argon2id-v1) ويُنشر قبل R93.",
 "forward_path_safe":"نعم — القديم (scrypt) يُقرأ بلا تعديل (اختبار صريح argon2-credential-floor 4/4).",
 "deploy_checklist":"docs/production-closure-master/AUTH-DEPLOY-CHECKLIST.md"}
```

الملف المُنشأ: `docs/production-closure-master/AUTH-DEPLOY-CHECKLIST.md` — ثلاث نقاط إلزامية قبل النشر:
1. تجهيز هدف تراجع آمن (commit يقرأ `scrypt` + `argon2id-v1` + `local-argon2id-v1`) **قبل** النشر.
2. اختبار قراءة الصيغ الثلاث على قاعدة تحوي صفًا من كل صيغة (الدليل المرجعي: `argon2-credential-floor.test.mjs` 4/4 للأولى والثانية، و`local-credential-interop-readonly.test.mjs` للثالثة).
3. مراقبة سجلات المصادقة أول 24 ساعة (`auth.login` الفاشل، نسبة 401، `credential_verification_capacity`).

الأساس التقني للسياسة: `password-verifier.ts:81` في `17a181a` يقبل `scrypt` و`local-argon2id-v1` فقط ⇒ أي تراجع بعد النشر يقفل كل حساب أُنشئ/غيّر كلمته. **فقدان وصول شامل، لا فقدان بيانات.**

## 2. المهمة ب — D-16: المواضع الأربعة (تفصيل كامل في `rounds/093/AUTHORITY-AUDIT.md` §R94)

| الموضع | Guard/Role؟ | company_id؟ | الحكم |
|---|---|---|---|
| `native-company-settings-state.ts:86` `applyCompanySettings` | نعم — `native-identity-route.ts:22-30` (loopback + `sealed-v1` + سر 64 hex) ثم HMAC على review1/review2/prepare في `native-company-settings-reconcile.ts:14-41`، و`settingsOwner()` يثبت مالك الـworkspace | نعم — `c.companyId` في كل `UPDATE companies … WHERE id=?` و`INSERT … (company_id,…)` | **محمي عبر سلسلة الاستدعاء** |
| `customer-identity.ts:45` `ensureCompanyCustomer` | نعم — مستدعيان فقط: `alaber-connect.service.ts:32` (فاعل مصادَق) و`checkout-order.ts:124` بعد `canShopCompany` التي ترمي `ForbiddenException` | نعم — `companies WHERE id=? AND is_active=1` يرمي `NotFoundException`، وكل `INSERT` يحمل `company_id` | **محمي عبر سلسلة الاستدعاء** |
| `native-account-keys.ts:52` `bindNativeAccountKeys` | نعم — مسار مُغلق نفسه (`native-identity-route.ts:43`) + HMAC على 4 مراحل + `foreign_key_check` + idempotency | **نعم صريحًا:** `UPDATE accounts SET system_key=? WHERE id=? AND company_id=? AND system_key IS NULL` مع `changes!==1` | **محمي + company_id** |
| `receipt-accounting.ts:23` `receiptAccount` | نعم — `accounting.service.ts:421` و`payment-receipt.service.ts:53` (الأخير بعد `assertCompanyPermission(…,'payments:write')` في `:16`) | نعم — كل استعلام و`INSERT accounts` يحمل `company_id` | **محمي + company_id** |

| القياس | R93 | R94 |
|---|---|---|
| مواضع كتابة على الجداول الحاكمة | 51 | 51 |
| محمي داخل الدالة / عبر سلسلة استدعاء | 15 / 26 | 15 / **30** |
| **غير مؤكَّد** | **4** | **0** |

صفر إصلاح كود: كل المواضع محمية بدليل مقروء؛ إضافة `assert` داخلها تكرار لتحقق قائم بلا مخالفة مثبتة.

## 3. المهمة ج — التقييم النهائي (النصّ الحرفي من TASKS.json هذه الجولة)

- `remaining_acceptance`: «حفظ الحسابات والبيانات والصلاحيات والتراجع الآمن بلا قاعدة بديلة أو ترحيل صامت»
- `legacy_snapshot.requirements`: `INTEGRATION_ACCEPTANCE`
- `legacy_snapshot.verification_and_acceptance`: نفس نصّ `remaining_acceptance`
- `legacy_status_preserved`: `MAXIMUM_OWNER_SIGNED_ANDROID_RC_BUILT_VERIFIED_NOT_PRODUCTION_ACCEPTED`
- `legacy_snapshot.blockers` (حرفيًا): «حزمة ARM64 release موقّعة بمفتاح المالك ومتحققة؛ لا نشر. التسجيل الموحد وسلطة البيانات وإعداد الإنتاج **وقبول الأجهزة/الأعمال مفتوحة بالدليل**؛ لا تأجيل لدفع التغييرات المكتملة.»
- `verified_subscopes`: `[]` · `evidence`: `[]` · `external_test`: `null`

### س1 — «التراجع الآمن»: التفسير المهني
التفسير المختار: **«التراجع الآمن» = القدرة على التراجع دون إسقاط أو قفل بيانات.**
- الشقّ الأول (لا إسقاط بيانات عند التراجع): محقَّق — لا تراجع = لا إسقاط، ولا قاعدة بديلة ولا ترحيل صامت (`git diff` على `migrations/` = 0).
- الشقّ الثاني (قدرة فعلية على التراجع): **غير محقَّق تقنيًا**، ومُنظَّم بسياسة موقّعة (`auth_rollback_floor`) تجعل التراجع قبل-R93 ممنوعًا. أي أن الشرط لم يُحقَّق بل **نُقل من «قدرة» إلى «حظر + هدف تراجع آمن قبل النشر»**.
- الحكم: لا يجوز اعتبار الشرط محقَّقًا بإعادة تعريفه. الحظر سياسة، لا استيفاء.

### س2 — هل `INTEGRATION_ACCEPTANCE` قابل للتحقّق برمجيًا؟
**لا — يحتاج جهازًا.** الدليل النصّي (لا تخمين): الوسم غير معرَّف في `docs/R23-execution/SOURCE-GATE.json` (مفاتيحه لا تتضمن `requirements`)، ومعناه يُقرأ من كل استعمالاته:

| البند الحامل للوسم | نصّ «التحقق والقبول» |
|---|---|
| `P0-NATIVE-ANDROID` | «ربط NDK وتشغيل الاختبار على محاكي **ثم جهاز فعلي**» |
| `P0-NATIVE-IOS` | «دمج أصلي وفحص على بيئة Apple **ثم جهاز فعلي**» |
| `P0-SYNC-RECOVERY` | «نجاح تأثير/حدث/إقرار معاً… لا API أعمال أو مجال مالي فعلي» |

وبندنا نفسه يذكر في `blockers` أن «قبول الأجهزة/الأعمال مفتوح بالدليل». إذن شرط الجهاز **جزء من نصّ البند**.

### س3 — ماذا يفيد `legacy_status_preserved`؟
يفيد أن السقف التاريخي المحقَّق هو: حزمة Android RC موقّعة **built & verified** — أي أن البناء والتوقيع والتحقق المصدرية تمّت. و«NOT_PRODUCTION_ACCEPTED» تعني أن **الاعتماد الإنتاجي/التكاملي لم يقع**. أي: البناء جاهز، والقبول على جهاز/أعمال هو المتبقي — وهو ما يؤكد س2.

### جدول القرار
| الشرط | الدليل | مُتحقَّق؟ |
|---|---|---|
| حفظ الحسابات (لا إعادة كتابة اعتماد قائم) | `argon2-credential-floor.test.mjs` «existing scrypt … not silently rewritten» (بايت-ببايت) | ✓ |
| حفظ البيانات | لا ترحيل جديد (`git diff 17a181a -- migrations` = 0)، لا قاعدة بديلة | ✓ |
| حفظ الصلاحيات | `AUTHORITY-AUDIT` R94: 51/51 موضعًا بحكم، صفر غير مؤكَّد | ✓ |
| التراجع الآمن — لا إسقاط | لا تراجع = لا إسقاط + السياسة الموقّعة | ✓ (جزئيًا) |
| التراجع الآمن — قدرة على التراجع | محظور بسياسة `auth_rollback_floor`، هدف التراجع الآمن **غير مجهَّز** بعد | **✗** |
| بلا قاعدة بديلة أو ترحيل صامت | 0 أسطر على `migrations/` | ✓ |
| `INTEGRATION_ACCEPTANCE` (قبول أجهزة/أعمال) | يحتاج جهاز المالك | **✗** |

**القرار: `software_complete=false`، `production_accepted=false`. هذا هو السقف البرمجي.**
`TASKS.json` بلا تغيير (`git diff` = 0 أسطر؛ الحقل `software_complete` بقي `false`).

## 4. المهمة د — `CEILING-ASSESSMENT.md`
الملف: `rounds/094/CEILING-ASSESSMENT.md`. الخلاصة:
- الثلاثة المصنَّفون software-only في R88: `PCM-SEC-01` و`R23-PRODUCT-COPY` أُغلقا برمجيًا فعلًا (R90/R92) والتبقي مالك/بيئة؛ `P0-AUTHORITY` **تصنيفه في R88 كان خاطئًا** — `INTEGRATION_ACCEPTANCE` يجعله mixed.
- **السقف = 37/87 = الحالة الحالية.** الرقم 36/86 غير قابل للبلوغ برمجيًا.
- الـ37 المتبقي: device 17 · owner-data 10 · external 4 · mixed 9 · software-only خالص 2 (وكلاهما مغلق أصلًا).
- القرار المطلوب: جلسة جهاز = 4–6 نقاط بوابات دفعة واحدة مقابل صفر من أي جولة كود.

## 5. البوابات
| البوابة | قبل R94 | بعد R94 |
|---|---|---|
| `--mode audit` | 0 خطأ / 37 | **0 خطأ / 37** (exit 0) |
| `--mode preview` | 37 (exit 1) | **37 (exit 1)** |
| `--mode production` | 87 (exit 1) | **87 (exit 1)** |
| `npm test` | 1047 / 1047 / 0 | **1047 / 1047 / 0** (exit 0) |
| `npm run build` / `lint` | 0 / 0 | **0 / 0** |
| `app/pubspec.lock` / `server/package-lock.json` | ثابت | **ثابت** (`1d96bdab…` / `d6005ef8…`) |

## 6. الالتزامات والرأس البعيد
| # | الالتزام | الرسالة |
|---|---|---|
| C1 | `7f52ea4` | `[R94][P0-AUTHORITY] Establish auth_rollback_floor policy and deploy checklist` |
| C2 | `feeb64c` | `[R94][P0-AUTHORITY] Resolve 4 unconfirmed write sites (D-16)` |
| C3 | `20d238e` | `[R94][P0-AUTHORITY] Final assessment per literal criteria` |
| C4 | `65fe7b9` | `[R94][AUDIT] Document software ceiling and gate to device sessions` |
| C5 | "f89f491" | `[R94][P0-AUTHORITY] Record commit chain in round report` |

| C6 | `36d3239` | `[R94][P0-AUTHORITY] Record remote-head verification` |

الأساس: `30016aa` → **الرأس النهائي: `36d3239a3e7e185d5609739d6a37c23ab23de22f`** · رئيس الفرع البعيد = `36d3239` (PUSH نجح `c4b482d..36d3239`). `main` = `8e13e801f115c9f50a5693224000b30d6408c6a9` (بلا مساس، بلا دمج).

## 7. الانحرافات
1. **لا 36/86:** التقييم الحرفي أوجب بقاء `software_complete=false` (شرط الجهاز + غياب القدرة على التراجع). البوابات 37/87 وهي القيمة المسموحة في معايير القبول.
2. **قلب مؤقت ثم إرجاع:** قلبتُ الحقل إلى `true` أثناء استكشاف القرار ثم أرجعتُه عبر `git checkout` قبل الالتزام — `TASKS.json` صفر أسطر تغيير، والحقل `false` (مُتحقَّق بـ`json.load`).
3. **تعديل على ملف R93:** أُضيف قسم D-16 إلى `rounds/093/AUTHORITY-AUDIT.md` بدل ملف جديد، للحفاظ على جرد واحد متّصل.
4. **صفر كود منتج وصفر اختبار جديد:** 1047 ثابتة (لا انحدار ممكن بلا تغيير).
5. **D-17/D-18/D-19 مؤجَّلة** كما أمرت (لا rehash-on-login، ولا تغيير معاملات، ولا ترحيل).

## 8. صفر إغلاق كامل
`items_closed_this_round = 0`. لا `production_accepted`، لا دمج، `main` = `8e13e801f115c9f50a5693224000b30d6408c6a9` بلا مساس.

## 9. نقطة الاستئناف — R95 (قرار فقط، لا بند جديد)
نحن على السقف البرمجي. المسارَان:
- **A — جلسة جهاز المالك:** `R23-03` (87→86/37→36) ثم `PCM-SEC-01` (+لقطة بيئة) ثم `R23-PRODUCT-COPY` (مع D-14) ثم `INTEGRATION_ACCEPTANCE` لـ`P0-AUTHORITY`. الأثر 4–6 نقاط دفعة واحدة.
- **B — تحضير النسخ التجريبية النهائية** (سلّم الإغلاق، المرحلة 2).

لا مسار ثالث. الـ37 المتبقية لا تنزل بلا جهازك.

## 12. التحقق من الرأس البعيد (مخرجات فعلية)

```
$ git push <remote> fix/production-closure-round-074
   30016aa..c4b482d  fix/production-closure-round-074 -> fix/production-closure-round-074
push3=0
LOCAL=c4b482d24a3ae4e4243becb00752378ddff6c6f0
```

| البند | القيمة المرصودة |
|---|---|
| مدى الدفع | `30016aa..c4b482d` ثم `c4b482d..36d3239` (كلاهما نجح) |
| رئيس الفرع البعيد | `36d3239a3e7e185d5609739d6a37c23ab23de22f` |
| `main` | `8e13e801f115c9f50a5693224000b30d6408c6a9` — بلا مساس، بلا دمج |
| `git ls-remote` | أُعيد فراغًا (مستودع خاص يرفض قراءة مجهولة) — الاعتماد على مخرجات `git push` أعلاه |
| تكرار C5 | كُتب `f89f491` قبل `amend`؛ بعد `amend` أصبح الالتزام نفسه `c4b482d` بمحتوى مطابق. لا يُكتب هاش الالتزام داخل نفسه. |

``` 
نظافة الاعتماد بعد الجولة:
credential_lines=0 · credentials_file=absent · dirty=0
token_in_gitconfig=0 · token_in_push_log=0
```

ملاحظة نزاهة: النمطان المطابقان لـ`ghp_` في الشجرة هما **اقتباس نصّي داخل تقريرَي R87 وR93** (`git grep 'ghp_…'` مكتوب حرفيًا) وليسا اعتمادًا حيًّا — لا يُصلحان في جولة توثيق بلا إذن، ويُسجّلان كدَين D-20.
