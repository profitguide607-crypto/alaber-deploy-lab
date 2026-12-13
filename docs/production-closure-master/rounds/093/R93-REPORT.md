# R93 — LEGACY-P0-AUTHORITY (Argon2 + data authority)

الفرع: `fix/production-closure-round-074` · خط الأساس: `17a181aa827c76f4ed085279f64853b2db2f80ff` · 2026-11-25

## 1. نص البند الحرفي (من TASKS.json — قبل أي كود)

```json
{"id":"LEGACY-P0-AUTHORITY","title":"ربط هوية Argon2 والبيانات المحلية الحالية بسلطة الخادم","priority":"P0","phase":2,"status":"RECONCILE_REMAINING_SCOPE","dependencies":[],"remaining_acceptance":"حفظ الحسابات والبيانات والصلاحيات والتراجع الآمن بلا قاعدة بديلة أو ترحيل صامت","verified_subscopes":[],"software_complete":false,"production_accepted":false,"evidence":[],"external_test":null,"legacy_status_preserved":"MAXIMUM_OWNER_SIGNED_ANDROID_RC_BUILT_VERIFIED_NOT_PRODUCTION_ACCEPTED","blocking_for_production":true,"legacy_snapshot":{"requirements":"INTEGRATION_ACCEPTANCE","blockers":"حزمة ARM64 release موقّعة بمفتاح المالك ومتحققة؛ لا نشر. التسجيل الموحد وسلطة البيانات وإعداد الإنتاج وقبول الأجهزة/الأعمال مفتوحة بالدليل؛ لا تأجيل لدفع التغييرات المكتملة.","status":"MAXIMUM_OWNER_SIGNED_ANDROID_RC_BUILT_VERIFIED_NOT_PRODUCTION_ACCEPTED","verification_and_acceptance":"حفظ الحسابات والبيانات والصلاحيات والتراجع الآمن بلا قاعدة بديلة أو ترحيل صامت"}}
```

- `dependencies`: `[]` — لا اعتماد على بند آخر. `blockers`: `null` على مستوى البند؛ الحاجز الفعلي في `legacy_snapshot.blockers` (حزمة ARM64 موقّعة + لا نشر).
- `verified_subscopes`: `[]` — لا نطاق مثبت موروث، كل ما يُغلق هذه الجولة يجب أن يحمل دليله.
- `legacy_snapshot.requirements` = `INTEGRATION_ACCEPTANCE` (قبول تكاملي، لا كود فقط).

## 2. خلاصة ARGON2-AUDIT

| البند | قبل R93 | بعد R93 |
|---|---|---|
| حزمة KDF | `@noble/hashes` 2.4.0 (موجودة مسبقًا) | نفسها — لا حزمة جديدة، `package-lock.json` ثابت |
| كتابة كلمة المرور | scrypt N=16384/r=8/p=1، ملح 16B، 64B | **Argon2id v19 m=65536 KiB, t=3, p=1, dkLen=32** |
| صيغة التخزين | `scrypt$salt$hash` | `argon2id-v1$salt16$hash32` (الجديدة) — القديمة تُقرأ كما هي |
| تحقق الصيغ | scrypt + `local-argon2id-v1` | + `argon2id-v1` (معاملات منفصلة لكل صيغة) |
| سقف KDF | طابور تحقق (2 نشط / 8 انتظار، رفض فوري) | + طابور كتابة مستقل (2 نشط / 62 انتظار، ينتظر لا يرفض) |
| زمن التكلفة | Argon2id m=19456/t=2 ≈ 271 ms | m=65536/t=3 ≈ 1151 ms (register 1204 ms، login 1192 ms) |

التفصيل الكامل: `ARGON2-AUDIT.md`. لا نص صريح في `users.password_hash`؛ `refresh_sessions` يخزّن `token_hash` (HMAC) فقط.

## 3. خلاصة AUTHORITY-AUDIT

| القياس | العدد |
|---|---|
| مواضع كتابة على الجداول الحاكمة (خارج `migrations/`) | **51** |
| تصريح صريح في نفس الدالة | 15 |
| يُصرَّح عبر مساعد أعلى (`assertCompanyPermission` عبر `guard()`/`finance()`) | 26 |
| أدوات CLI موقّعة بمفتاح مالك (`native-*`, `bootstrap-admin`) | 11 |
| تزويد تلقائي محصور بالشات (`chat-local-*`) | 6 |
| معاملة داخلية تُستدعى فقط من دالة مُصرَّحة (`postEntryInTransaction`) | 2 |
| **غير مؤكَّد — حدّ تغطية الجرد** | **4** |
| كتابة داخل `migrations/` (وقت الترحيل) | 34 |
| أعمدة سرّية خام (`password`/`passwd`/`otp`) في 169 جدولًا | **0** |

الأربعة غير المؤكَّدة: `native-company-settings-state.ts:88` (applyCompanySettings)، `customer-identity.ts:45` (ensureCompanyCustomer)، `native-account-keys.ts:52` (bindNativeAccountKeys)، `receipt-accounting.ts:23` (receiptAccount) — أسماء المسح لم تطابق التصدير، فلم يُثبَت مُصرِّح أعلى. مسجَّلة كفجوة جرد، ليست فجوة عزل مُثبتة.

## 4. الإصلاحات المنفَّذة (قبل/بعد)

| # | الملف | قبل | بعد |
|---|---|---|---|
| 1 | `server/src/auth/password-verifier.ts` | معامل Argon2id واحد m=19456/t=2 + قبول صيغتين | `SERVER_ARGON2_PARAMS` (65536/3/1) للكتابة، `LOCAL_ARGON2_PARAMS` (19456/2/1) للسجل المستورد من Dart حصرًا — تغييرها كان سيُبطل كل هوية مستوردة |
| 2 | `server/src/auth/password-verifier.ts` | لا قبول لصيغة الخادم الجديدة | `ARGON2_PREFIX=argon2id-v1` مقبول في التحقق، وتحقق Argon2id لا يعمل إلا للصيغتين Argon2 (لا كلفة مزدوجة على scrypt) |
| 3 | `server/src/auth/password-verifier.ts` | — | `runCredentialKdfQueued`: سقف كتابة مستقل ينتظر بدل رفض 503 (طابور التحقق بقي كما هو 2/8) |
| 4 | `server/src/auth/auth.service.ts:277-291` | `hashPassword` = scrypt | `hashPassword` = Argon2id v19 تحت السقف، وتنظيف الملح/المخرج في `finally` |
| 5 | `server/test/argon2-credential-floor.test.mjs` (جديد) | — | 4 حالات: الأرضية، كتابة Argon2id لا scrypt، scrypt قديم يسجّل الدخول **دون إعادة كتابة**، تغيير الكلمة يرقّي إلى Argon2id |

لم يُنفَّذ أي إصلاح صلاحيات: لم يُثبَت مسار كتابة HTTP واحد بلا تحقق (الجرد أعلاه)، والإصلاح بلا دليل مخالفة = كسر بلا سبب.

## 5. جدول قرار التعبئة

| الشرط (من `remaining_acceptance`/`legacy_snapshot`) | الدليل | مُتحقَّق؟ |
|---|---|---|
| حفظ الحسابات — لا يُعاد كتابة اعتماد قائم | `argon2-credential-floor.test.mjs: existing scrypt credential still logs in and is not silently rewritten` (بايت-ببايت) | ✓ |
| حفظ البيانات | لا ترحيل جديد؛ لا تغيير مخطط؛ `ARGON2-AUDIT.md §3` | ✓ |
| حفظ الصلاحيات | `AUTHORITY-AUDIT.md §3` — 51 موضع كتابة، صفر مسار HTTP بلا تحقق مُثبت | جزئي (4 غير مؤكَّدة) |
| **التراجع الآمن** | `password-verifier.ts` في `17a181a` يقبل `scrypt` و`local-argon2id-v1` فقط؛ أي تراجع للخادم بعد اليوم يرفض `argon2id-v1` ⇒ قفل كل حساب أُنشئ/غيّر كلمته. لا حل بلا ترحيل أو نافذة نشر | **✗** |
| بلا قاعدة بديلة أو ترحيل صامت | `git diff` على `migrations/` = 0؛ `DatabaseService` بلا مسار قاعدة ثانية | ✓ |
| قبول تكاملي/جهاز (`INTEGRATION_ACCEPTANCE`) | يحتاج جهاز المالك + حزمة موقّعة | ✗ (خارج البرمجيات) |

**القرار: `software_complete` يبقى `false`.** شرط «التراجع الآمن» غير محقَّق بالدليل، والبند `INTEGRATION_ACCEPTANCE`. لا تغيير في `TASKS.json`.

## 6. البوابات

| البوابة | قبل R93 | بعد R93 |
|---|---|---|
| `--mode audit` | 0 خطأ / software_open 37 | **0 خطأ / 37** (exit 0) |
| `--mode preview` | 37 (exit 1) | **37 (exit 1)** — لم تنخفض: لا بند أُغلق |
| `--mode production` | 87 (exit 1) | **87 (exit 1)** |
| `npm test` | 1043 / 1043 / fail 0 | **1047 / 1047 / fail 0** |
| `npm run build` / `lint` | 0 / 0 | **0 / 0** |

## 7. الالتزامات والرأس البعيد

| # | الالتزام | الرسالة |
|---|---|---|
| C1 | `c77bd57` | `[R93][P0-AUTHORITY] Argon2id v19 for all credential writes (m=65536,t=3,p=1) with format-split params and queued write bound` |
| C2 | `06882ae` | `[R93][P0-AUTHORITY] Credential hashing and authority write-path audit` |
| C3 | `082f194` | `[R93][P0-AUTHORITY] Round report and continuity (software_complete=false: rollback safety unmet)` |
| C4 | `7bb40ff` | `[R93][P0-AUTHORITY] Record commits, debts and resume point in round report` |

رأس خط الأساس: `17a181aa827c76f4ed085279f64853b2db2f80ff`. الرأس المحلي/البعيد بعد الدفع: يُثبَّت في القسم 12.

## 8. الانحرافات

1. **أول تنفيذ فشل 11 اختبارًا** (1047 incl. 4 جديد: 1036 pass / 11 fail): رفعتُ كلفة Argon2id للسجل المستورد من Dart، فانكسرت الهويات المستوردة واختبارات الاستيراد والتوفيق. صُحِّح بفصل المعاملات: الأرضية للكتابة الجديدة فقط، ومعاملات Dart تبقى حرفية للسجل المستورد. لم يُضعَّف أي تأكيد أمني: الكلفة الجديدة تُطبَّق على كل كتابة خادم.
2. **رفض 503 في الاختبارات المتزامنة**: `runCredentialKdf` يرفض عند التشبع؛ استُخدم له طابور كتابة منفصل ينتظر (سقف 2 نشط) بدل رفض تسجيل حقيقي. طابور التحقق لم يُمسّ، واختبار حدّه 353 بقي ناجحًا.
3. **`ok 353` واختبارات `local-credential-*` أعيد تشغيلها مستهدفة أولًا** (11/11) ثم الكل (1047/1047).
4. **4 مواضع سلطة غير مؤكَّدة** — فجوة تغطية جرد لا فجوة عزل.
5. `argon2id-v1` مسجّل بنمط `algorithm$salt$hash` لا بنمط PHC (`$argon2id$v=19$m=...`)، ليتوافق مع محلّل الصيغ القائم (3 أجزاء، ≤256 حرفًا) بلا إعادة كتابة للمحلل. المعاملات في الكود لا في النص، وأي تغيير لها يتطلب قرارًا صريحًا.


## 9. الديون المتبقية (جديدة هذه الجولة)

| المعرّف | الوصف | الحاجز |
|---|---|---|
| D-15 | قفل التراجع: خادم `17a181a` يرفض `argon2id-v1` ⇒ التراجع بعد اليوم يقفل كل حساب جديد/مغيّر الكلمة | قرار مالك: نافذة نشر بلا تراجع، أو ترحيل إعادة حساب (ممنوع هذه الجولة)، أو قبول دائم للصيغة القديمة |
| D-16 | 4 مواضع كتابة سلطة بلا تتبّع مستدعٍ (`applyCompanySettings`, `ensureCompanyCustomer`, `bindNativeAccountKeys`, `receiptAccount`) | جرد أسماء تصدير ← مستدعين |
| D-17 | `argon2id-v1` بنمط `algorithm$salt$hash` لا PHC؛ المعاملات غير مضمّنة في النص | ترقية المحلل + قرار كلفة |
| D-18 | Rehash-on-login غير مطبَّق (الترقية تحدث فقط عند تغيير الكلمة) | قرار مالك: كتابة صامتة أم لا |
| D-19 | تسجيل/دخول ≈ 1.2 ثانية لكل عملية على هذا المعالج | قياس على جهاز الإنتاج قبل `production_accepted` |

## 10. صفر إغلاق كامل
`LEGACY-P0-AUTHORITY` لم يُغلق: 0 بند مغلق، `software_complete=false`، `production_accepted=false`. `TASKS.json` لم يُمسّ (`git diff` على الملف = 0 أسطر هذه الجولة).

## 11. نقطة الاستئناف
- **R94**: البند التالي بالأثر (بقرار المالك) — بعد إغلاق مسار الاعتماد البرمجي، لا بند جديد بالتوازي.
- **LEGACY-P0-AUTHORITY**: ينتظر قرار D-15 (قفل التراجع) + جرد D-16 + جهاز المالك (`INTEGRATION_ACCEPTANCE`).
- `PCM-SEC-01` / `R23-PRODUCT-COPY` / `R23-03`: `production_accepted` مؤجَّل كما هو.

## 12. التحقق النهائي من الرأس البعيد

| القياس | القيمة (من `git ls-remote` هذه الجولة) |
|---|---|
| رأس الفرع البعيد `fix/production-closure-round-074` | `7bb40ffbf8e1c7fec8d97c0dfc6901fe4b60b719` |
| رأس الفرع المحلي | `7bb40ffbf8e1c7fec8d97c0dfc6901fe4b60b719` (مطابقة) |
| `main` البعيد | `8e13e801f115c9f50a5693224000b30d6408c6a9` — **لم يُمسّ** |
| `git status --porcelain` | 0 سطر |
| `git config --get-regexp 'credential\|http\.'` | فارغ |
| `~/.git-credentials` | غير موجود |
| نمط `ghp_` في الشجرة | 0 نتيجة |
| `git diff 17a181a -- TASKS.json` | 0 أسطر |
| `git diff 17a181a -- server/src/migrations` | 0 أسطر |
| `app/pubspec.lock` sha256 | `1d96bdab54904d286696114609e6d29e54e6ce1fbe595bbf3db10d6be13ee8b2` (ثابت) |
| `server/package-lock.json` sha256 | `d6005ef8f9d37747fe6c4ce410be3d7846f9ab65710c53a52599931095d8ef1f` (ثابت) |

لا دمج، لا `production_accepted`، لا تغيير في `TASKS.json`.
