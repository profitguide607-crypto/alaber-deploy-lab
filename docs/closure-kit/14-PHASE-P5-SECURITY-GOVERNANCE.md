# 14 — المرحلة PH-5: الأمن والحوكمة والتراخيص
## SECURITY & GOVERNANCE · المدة: 12–18 يوماً

---

## 1. بوابة الدخول
- PH-4 `CLOSED` + `v0.4.0-ph4` موسوم.

---

## 2. الوضع الحالي (ما هو قوي فعلاً — لا تُعِده)
| العنصر | الدليل | التقييم |
|---|---|---|
| كلمات المرور | `auth.service.ts`: scrypt + `timingSafeEqual` | ✅ جيد |
| الجلسات | access 15د / refresh 30ي + عائلات تدوير | ✅ جيد |
| قفل المحاولات | 10/15د + حماية تعداد بـ`dummyHash` | ✅ جيد |
| SSRF | `security/egress-policy.ts`: BlockList لكل RFC1918 + HTTPS + allowlist | ✅ ممتاز |
| تحقق المدخلات | `ValidationPipe({whitelist, transform})` | ✅ |
| حد الحجم | 1MB bodyLimit | ✅ |
| CORS | إلزامي في الإنتاج (يفشل الإقلاع بدونه) | ✅ |
| حد الملفات | `check-line-limits.py` في CI | ✅ |

**ما ينقص:** CSP/HSTS/Permissions-Policy · rate limit عام · MFA · KMS · تشفير PII · فحص رفع الملفات · DAST/SAST · LICENSE/NOTICE · خصوصية/شروط · DPA/RoPA/DSAR.

---

## 3. المهام

### T-5-06 · الرؤوس الأمنية الكاملة
`security-headers.ts` فيه اليوم 3 رؤوس (nosniff / DENY / no-referrer). أضف:
`Strict-Transport-Security: max-age=31536000; includeSubDomains` · `Content-Security-Policy: default-src 'self'; object-src 'none'; base-uri 'none'; frame-ancestors 'none'` · `Permissions-Policy: geolocation=(), camera=(), microphone=()` · `Cross-Origin-Opener-Policy: same-origin`.
**معيار:** اختبار يتحقق من وجود كل رأس على استجابة فعلية.

### T-0-05 · MFA للمديرين
TOTP إلزامي لكل دور إداري. تسجيل دخول إداري بلا كود = 401.
**معيار:** اختبار سلبي (بلا MFA = مرفوض) + اختبار إيجابي.

### T-0-08 · rate limiting عام
حد لكل مسار (مثلاً 100/دقيقة/مستخدم، 20/دقيقة/IP للمجهول) + حدود أشد للمصادقة (موجودة).
**معيار:** 429 بعد العتبة على مسار غير مصادقة — اختبار حمل بسيط بأرقام.

### T-0-07 · تقييد الاستماع
`main.ts` يستمع على `'0.0.0.0'`. غيّره إلى `HOST` قابل للتهيئة، والافتراضي `127.0.0.1`، مع `0.0.0.0` صريح للخادم المحلي **مع** جدار (allowlist شبكة + مصادقة إلزامية).
**معيار:** الإقلاع الافتراضي لا يستمع إلا على localhost + اختبار.

### T-5-02 · IDOR آلي
لكل مسار إداري: طلب بكيان شركة أخرى = 403/404 (لا 500، لا 200).
**معيار:** جدول مسار×كيان×نتيجة، كلها مرفوضة.

### T-5-03 · KMS + تشفير PII
حقول حساسة (هاتف/بريد/عنوان) مشفّرة أو مُجزّأة للبحث + مفاتيح مُدارة + تدوير مُسجَّل.
**معيار:** لا مفتاح في `.env` للإنتاج + اختبار فك التشفير + سجل تدوير.

### T-5-04 · فحص رفع الملفات
نوع (magic bytes لا امتداد) · حجم · تخزين خاص · روابط موقّعة مؤقتة · منع تنفيذ.
**معيار:** exe/oversize/type-mismatch كلها مرفوضة.

### T-5-05 · DAST/SAST
OWASP ZAP على staging + فحص الاعتماديات + فحص artifact.
**معيار:** صفر Critical/High مفتوح، وتقرير محفوظ في `artifacts/reports/<sha>/`.

### T-5-01 · مصفوفة ASVS 5.0 L2
17 فصلاً، ~350 متطلباً → صفّها للمنطبق (~180–220 في هذه المنصة) وأعطِ كل واحد: `VERIFIED / CODED / MISSING / N/A` بدليل.
**معيار:** ≥95% من المنطبق `VERIFIED`، والنسبة محسوبة في التقرير.

### T-0-04 · الحوكمة القانونية (حزمة النشر)
| الملف | المعيار |
|---|---|
| `LICENSE` | موجود + نوعه مطابق لقرار `ADR-001` |
| `THIRD-PARTY-NOTICES.md` | كل اعتمادية بترخيصها؛ لا Copyleft مفروض |
| `PRIVACY-POLICY.md` (منشورة) | رابط عام يعيد 200 |
| `TERMS-OF-USE.md` (منشورة) | رابط عام يعيد 200 |
| `SECURITY.md` | قناة إبلاغ + SLA |
| `RoPA.md` | سجل معالجة البيانات |
| `DPA-TEMPLATE.md` | مع الاستضافة/الرسائل/LLM |
| `ACCOUNT-DELETION.md` | مسار حذف فعّال (متطلب متاجر) |
**معيار:** 8/8 موجودة أو `DEFERRED` بتاريخ موقّع.

---

## 4. بوابة الخروج (G-5)
```text
[ ] G-5-A  ASVS L2 ≥95% بمصفوفة منشورة
[ ] G-5-B  IDOR آلي لكل مسار إداري
[ ] G-5-C  CSP+HSTS+Permissions+rate limit+MFA
[ ] G-5-D  DAST/SAST بلا Critical/High
[ ] G-5-E  8 ملفات حوكمة (أو DEFERRED)
[ ] G-5-F  KMS + تدوير + PII + فحص رفع
[ ] RPT-5 + وسم v0.5.0-ph5
```

---

## 5. الفخاخ
1. **إعادة بناء ما هو موجود** — المصادقة وSSRF جيدان؛ لا تلمسهما بلا سبب.
2. **إعلان «آمن» بعد DAST واحد** — DAST يكتشف السطح لا المنطق؛ يلزم IDOR يدوي/آلي لكل مسار.
3. **CSP يكسر التطبيق** — ابدأ بـ`report-only` ثم افرض.
4. **نسيان Web ضمن CSP** — Flutter Web يحتاج ضبطاً دقيقاً لـ`script-src`/`wasm-unsafe-eval`.
5. **تأجيل LICENSE** — يمنع أي نشر تجاري بلا بديل.
