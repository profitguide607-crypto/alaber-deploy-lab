# R93 — ARGON2 / CREDENTIAL HASHING AUDIT
Branch `fix/production-closure-round-074` · baseline `17a181aa827c76f4ed085279f64853b2db2f80ff` · 2026-11-25

## 1. الحزم
| الحزمة | الإصدار | الحالة |
|---|---|---|
| `argon2` (native) | — | غير مثبّتة |
| `@node-rs/argon2` | — | غير مثبّتة |
| `@noble/hashes` | 2.4.0 | مثبّتة — `argon2.js` (Argon2id JS خالص) |
| `bcrypt` / `scrypt` (npm) | — | غير مثبّتة |

إجمالي اعتماديات `server/package.json` = 13. لا حزمة KDF إضافية مطلوبة؛ Argon2id متاح عبر `@noble/hashes` وموجود في شجرة الاعتماد مسبقًا (لا تغيير في `package-lock.json`، sha256 ثابت).

## 2. جدول المواضع
| الموقع | الخوارزمية | المعاملات | التخزين | متوافق مع Argon2id؟ |
|---|---|---|---|---|
| `server/src/auth/auth.service.ts:280-282` (قبل R93) | scrypt (node crypto) | الافتراضي: N=16384, r=8, p=1، ملح 16B، مخرج 64B | `scrypt$<salt>$<hash>` في `users.password_hash` | لا — خوارزمية قديمة |
| `server/src/auth/auth.service.ts:277-291` (**بعد R93**) | **Argon2id v19** | **m=65536 KiB (64 MiB), t=3, p=1, dkLen=32, maxmem=128 MiB** | `argon2id-v1$<salt16B b64url>$<hash32B b64url>` | **نعم** — مطابق للأرضية |
| `server/src/auth/password-verifier.ts:73-103` | scrypt + Argon2id (+ `local-argon2id-v1` المستورد من Dart) | Argon2id كان m=19456/t=2 → **صار m=65536/t=3/p=1** (معامل واحد مشترك `ARGON2_PARAMS`) | يقرأ الصيغ الثلاث | نعم |
| `server/src/auth/password-verifier.ts:18-31` `runCredentialKdf` | سقف KDF على مستوى العملية | MAX_ACTIVE=2، طابور 8، رفض `credential_verification_capacity` | — | ضابط DoS لا KDF |
| `server/src/auth/auth.service.ts:314-316` `insertSession` | HMAC-SHA256 (`tokenHash`) | مفتاح `AUTH_JWT_SECRET`/`TOKEN_SECRET` | `refresh_sessions.token_hash` — **لا يُخزَّن التوكن الخام** | غير مطلوب (توكن عالي الإنتروبيا 48B) |
| `server/src/migrations/009_companies_accounts.ts:125-127` | لا شيء (قيمة حارسة) | `'!disabled!'` | `users` لحسابات الزوار `status='closed'` | غير قابل للتحقق (لا يُقبل ككلمة مرور) |
| `server/src/messaging/engine/chat-local-features.ts:11`، `chat-local-identity.ts:32` | لا شيء (قيمة حارسة) | `'!system-chat-only'`, `'!chat-only-no-password-login'` | `users` لحسابات الشات | غير قابل للتحقق |

## 3. تخزين كلمة المرور
`users.password_hash TEXT NOT NULL` (`001_identity.ts:6`) — لا حدّ طول على مستوى المخطط؛ الحدّ التطبيقي 256 حرفًا في `verifyStoredPassword:77`. لا يوجد `password` أو `password_salt` خام.

## 4. قياس التكلفة (هذه الجلسة)
| الإعداد | الزمن |
|---|---|
| Argon2id m=19456, t=2 (القديم) | 270.9 ms |
| Argon2id m=65536, t=3 (الجديد) | 1151.0 ms |
| `register()` كامل بعد التغيير | 1204 ms |
| `login()` كامل بعد التغيير | 1192 ms |

## 5. خطة الأثر على كلمات المرور القائمة
- **لا ترحيل صامت:** لا يُعاد كتابة أي `password_hash` عند تسجيل الدخول. تم التحقق باختبار `existing scrypt credential still logs in and is not silently rewritten` (بايت-ببايت مطابق بعد تسجيل الدخول).
- **رفع تدريجي طبيعي:** `changePassword()` يكتب Argon2id، فأي مستخدم يغيّر كلمته ينتقل تلقائيًا. Rehash-on-login **لم** يُطبَّق هذه الجولة (يتطلب قرار مالك صريح: يقصر عمر جلسات أو يضيف كتابة غير معلنة).
- **التوافق الخلفي:** `verifyStoredPassword` يقبل `scrypt$…` و`local-argon2id-v1$…` و`argon2id-v1$…`؛ اختبار الاستيراد Dart (`local-credential-interop-readonly`) بقي 6/6 دون تعديل.
