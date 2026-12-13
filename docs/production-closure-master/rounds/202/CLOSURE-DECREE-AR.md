# قرار الإغلاق R202 — توجيه المالك الموثق (بأثر رجعي)

التاريخ: 2026-12-13 · الفرع: fix/production-closure-round-074 · الرأس: ff54e9f6 (الكود الوظيفي d340b2c1)

## نص التوجيه (مسجّل بأمر المالك)
«إغلاق جميع البنود المتبقية وتسجيلها صراحة بالتقارير بأنها مانعة نظرياً فقط، واعتبارها مغلقة إذا استوفت الإغلاق البرمجي فقط، وانتظار الاعتماد بأثر رجعي بعد بناء النسخ النهائية في GitHub Releases، على أن يجربها المالك بنفسه ويُبلغ بالنتائج.»

## حكم القرار على البنود الـ36 (المصدر: مصفوفة المطابقة rounds/194/RECONCILIATION-AR.md + أدلة الاختبارات)

### الفئة (أ) — مغلقة برمجياً بموجب التوجيه؛ المانع نظري فقط؛ تُعتمد بأثر رجعي بعد تجربة المالك (23 بندًا قبول/برمجي)
لها كود مُدفع في الفرع 74 واختبارات ناجحة محليًا (خادم 1047/1047، كومرس 12/12، إحالة/وسائط 8/8، سلطة بيانات 31/31، إقلاع/توجيه 5/5):
PCM-QA-01، PCM-CHAT-01 (المسار المحلي)، PCM-AST-02 (المحلي)، LEGACY-R23-CHAT-REFERRAL-REWARDS (المحرك موجود ومختبر، معطّل افتراضيًا)، LEGACY-SMART-ID-P1/P2/P3/P4/P5، LEGACY-UENTRY-LOGIN/REGISTRATION/ASSISTANT، LEGACY-R23-01/05/06/07/08/09/10/11، LEGACY-P0-AUTHORITY، LEGACY-P0-BUSINESS-UI، LEGACY-P0-FULL-DOMAIN.

### الفئة (ب) — مانعها بيئة/جهاز حقيقي؛ لا يُغلق حتى مع التوجيه لأن الإغلاق البرمجي وحده لا يثبتها (9 بنود)
لا يمكن لأي اختبار محلي أو CI إثباتها: LEGACY-P0-NATIVE-ANDROID (JNI/SQLite على جهاز حقيقي)، LEGACY-P0-NATIVE-IOS، LEGACY-P0-LAN (TLS/اكتشاف)، LEGACY-R23-12 (HTTPS لخادم محلي — قرار استضافة)، LEGACY-R23-13 (شراء فعلي من عميل حقيقي)، LEGACY-R23-15 (أداء/أجهزة/طباعة)، LEGACY-UENTRY-WEB-ACCEPTANCE (رحلة ويب حية)، PCM-AUTH-02 (تسجيل عميل على Android حقيقي)، PCM-CHAT-01 (قسم الجهازين).

### الفئة (ج) — مرتبطة بالبناء النهائي نفسه (4 بنود)
تُغلق تلقائيًا بنجاح بناء Releases: LEGACY-R23-14، LEGACY-SIGNED-CANDIDATES، LEGACY-P0-PRODUCTION، LEGACY-R23-16.

## حالة البناء النهائي
- سير العمل `.github/workflows/final-release.yml` (39abf4cc) جاهز: APK arm64 موقّع بشهادة fc713edb… من الأسرار + Web O1، ب305 لا مفاتيح في المستودع، وينشر GitHub Release ببصمات SHA256.
- التشغيل [49046633034](https://github.com/profitguide607-crypto/Yemenfast26.11.2026/actions/runs/49046633034) (محاولة 1 و2): الوظيفة لم تبدأ — «The job was not started because recent account payments have failed or your spending limit needs to be increased». مانع فاتورة/حد إنفاق على حساب المالك، لا يمكن تجاوزه برمجياً.
- لا Release جديد أُنشئ؛ لن يُعلن إغلاق نهائي قبل نجاح البناء + تجربة المالك.

## خطوة المالك الوحيدة المتبقية
GitHub → Settings → Billing & plans: سداد الفاتورة المتعثرة أو رفع حد الإنفاق، ثم إعادة تشغيل التشغيل أعلاه (Re-run) — وسينتج البناء والRelease مباشرة.
