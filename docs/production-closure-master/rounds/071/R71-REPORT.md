# الجولة 71 — إزالة موانع حد الأسطر الثلاثة

فرع المراجعة `fix/production-closure-round-071` فوق الجولة 70. لا تغيير في الترحيلات أو الصلاحيات أو معايير القبول.

| الالتزام | التغيير | الدليل وحدوده |
|---|---|---|
| `a4c861cd17dabdc46952e20d96d2394d1e5f674f` | نقل مسودة سطر البيع الخاصة إلى جزء داخل المكتبة نفسها؛ الشاشة 506 ← 498 سطرًا | التحليل الموجّه بلا ملاحظات؛ اختبارا اختيار الدفع 2/2. ليس قبول دورة البيع. |
| `a7f117e945b1f30e5c582cbd3aa210fd7b604bc4` | فصل تهيئة خادم اختبارات HTTP؛ الملف 516 ← 487 سطرًا | بناء الخادم وlint والتحقق النحوي ناجحة؛ 3/3 اختبارات الصحة والهوية وقراءة الكتالوج وتهيئة HTTP. لم تنفذ اختبارات المعاملات القديمة. |
| `aebb59e969c58cfdb045d5980569b1461156c3f3` | نقل حالات ملفات أرشيف الشركة مع إبقاء قاعدة الاختبار المشتركة ودورة تنظيفها؛ الملف 688 ← 461 سطرًا | اختبار التشغيل الأول كشف خطأ في إدارة المرجع بعد الفصل، وأصلح؛ نجحت بعدها 22/22 من اختبارات النسخ والاستعادة. لا بيانات مالك فعلية ولا قبول جهاز. |

إعادة التحقق: `python3 scripts/check-line-limits.py` (نجاح، صفر موانع و39 تحذيرًا)؛ `node scripts/check-clean-product-source.mjs` و`git diff --check` ناجحان. من `server`: `npm run build && npm run lint` ثم `node --test --test-name-pattern='serves health|serves product catalog reads|HTTP bootstrap' test/api.test.mjs`. من `app`: `flutter test --no-pub test/features/manual_sales_payment_selector_test.dart` و`flutter test --no-pub test/company_business_backup_preview_test.dart test/company_archive_startup_test.dart test/company_archive_operational_fixture_test.dart`.

لم يغلق أي من الأربعين: 0/40؛ الاعتماد الإنتاجي 15/64 حسب السجل. بوابة التدقيق ناجحة؛ المعاينة 40 مانعًا؛ الإنتاج 90 مخالفة. لم تُغير حالات البنود. التالي: متابعة `LEGACY-R23-10` في عمليات تعديل العضوية والأدوار التي لم تُغط بعد، وفصل اختبار الجهاز وسلطة الخادم عن نتائج المصدر. لا دمج أو نشر.
