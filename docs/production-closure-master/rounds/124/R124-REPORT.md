# R124 — إغلاق بوابة الإصدار المحمي + جولة المعاينة البصرية (2026-12-02)

رأس الفرع عند بدء الجولة: `06f5819da1cdf181010031d78ef7976ec68e3485` (بعد دمج PR #9 لاعتماد المالك).

## 1) تهيئة أسرار بيئة الإنتاج (GitHub Environment: production)
تم إدخال الأسرار من خزنة المالك إلى بيئة `production` المحمية عبر stdin فقط:
- Secrets: `ALABER_ANDROID_KEYSTORE_BASE64`, `ALABER_ANDROID_KEYSTORE_BASE`, `ALABER_ANDROID_KEYSTORE_PASSWORD`, `ALABER_ANDROID_KEY_ALIAS`, `ALABER_ANDROID_KEY_PASSWORD`
- Variables: `ALABER_PRODUCTION_RELEASE_ENABLED=true`, `ALABER_PRODUCTION_API_URLS=https://alaberph.com/v1`, `ALABER_VALIDATED_API_BASE_URL=https://alaberph.com/v1`
- لم يُطبع أي قيمة في أي سجل أو محادثة؛ الملفات المؤقتة مُشطَبة (shred) بعد الاستخدام.
- تحقق سلسلة الثقة: شهادة `alaber-owner-release.p12` (alias `alaber-owner-2026`) بصمة SHA-256 = `fc713edbc2caf9df472bc987f8adca969e29b9e01d69b9a51e25e2182c36db32` — MATCH مع بصمة الاستمرارية، بلا تدوير مفاتيح.

## 2) إعادة تشغيل البوابات المحجوبة
- run `46943932045` (release-build.yml, production_release=true): خطوة «Validate protected release configuration» نجحت هذه المرة بعد إدخال الأسرار (كانت سبب الفشل في run `46822295739`)؛ البناء مستمر عند كتابة هذا التقرير.
- run `46943937717` (r23-review-candidates, publish_review=true): فشل verify بخطوة «Stage quota-independent draft review release» — `AssertionError: Existing published release is immutable` (scripts/review-release-delivery.py:104).
- run `46944552899` (إعادة بناء نفس المسار): نفس الفشل نفسه.

## 3) فجوة أدوات مفتوحة (G1 — بلا تعديل بوابات)
`review-release-delivery.py` يفترض أن إصدار المراجعة لكل SHA يُنشأ draft جديد؛ عند وجود إصدار منشور بنفس الاسم (`alaber-review-b2033-06f5819da1cd`) تفشل مرحلة stage. الإصلاح المطلوب لاحقاً: سلوك idempotent (كشف الإصدار المنشور نفسه والاكتفاء بالتحقق منه) — إصلاح كود لا تخفيف بوابة.
ملاحظة: الإصدار المنشور `alaber-review-b2033-06f5819da1cd` يحتوي فعلاً المجموعة الكاملة (24 أصل): APK arm64 (69,116,024) / armv7 (68,647,606) / AAB (141,716,740) + Linux tar.gz (82,860,825) + Windows zip (80,070,704) + Web zip (21,140,428) + Source zip (189,995,294) + كل ملفات التحقق.

## 4) جولة المعاينة البصرية بنقر حقيقي (نسخة ويب r123-head 382560bc33db، محلياً)
الأدلة (لقطات): 
- بداية باردة → شاشة الدخول: https://www.genspark.ai/api/files/s/fwECElvU
- حماية المسارات الإدارية بلا جلسة: /admin/users, /admin/customers, /admin/accounts-hub, /admin/companies → كلها تُعيد التوجيه إلى #/sign-in (لا تسرّب).
- شاشة /no-permission الجديدة تعمل: https://www.genspark.ai/api/files/s/UkNWpALf
- هيدر المتجر = «المتجر» (اسم الشاشة لا اسم العلامة): https://www.genspark.ai/api/files/s/4Vq93k2k
- حول التطبيق = «Yemen fast B2B» + 780525269: https://www.genspark.ai/api/files/s/cyDTd0Q7
- تسجيل الحساب بعد التعبئة والإرسال: https://www.genspark.ai/api/files/s/3hvKTGe0 — يبقى على /#/register (P0 قائم).

## 5) فجوات مفتوحة بعد الجولة
- P0: زر «إنشاء حساب» لا يستجيب آلياً (بلا طلب شبكة) — يحتاج تجربة بشرية بمتصفح حقيقي.
- G1: idempotency إصدارات المراجعة (أعلاه).
- P1: خطأ التهيئة الباردة «Incorrect locale information provided» + زمن إقلاع 25–60 ثانية.
