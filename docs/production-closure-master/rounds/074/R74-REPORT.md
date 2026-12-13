# الجولة 74 — حراس سلطة صلاحيات العضوية

الفرع `fix/production-closure-round-074` فوق `bb2ef98f508ece7cc51c430d11958c616c17cc39` (رأس R73).

## البندان الأعلى خطرًا (P0)
1. `LEGACY-SMART-ID-P3` — ربط الأجهزة والجلسات وإلغاء الثقة.
2. `LEGACY-R23-10` — فرض صلاحيات الجهاز والمستخدم من سلطة الخادم.

سطح الخطر المشترك: `server/src/auth/native-permission-import.ts` (92 سطرًا) و`server/src/auth/native-permission-reconciliation.ts` (77 سطرًا) عبر المسار الخاص `/v1/native/identity/import`.

## ما أُضيف
`server/test/native-permission-authority-guard.test.mjs` — 3 حالات، 3/3 ناجحة على المصدر الحالي:
- رفض الاستيراد عندما يكون المالك مُعلّقًا، دون كتابة أي صف صلاحية أو دور.
- إعادة إرسال الاستيراد بعد سحب الأدوار لا تعيد منح صلاحية مسحوبة.
- إعادة إرسال التزام التسوية تُرجع الإقرار الأصلي دون سجل تدقيق ثانٍ.

هذه أدلة إثبات على حراس قائمة، وليست إصلاحًا وظيفيًا.

## محاولة أُلغيت (لا تُحتسب إنجازًا)
محاولة منع منح عضوية الشركة للمستخدمين المعلّقين/المعلّقين-بانتظار-تغيير-كلمة-المرور في الاستيراد. المسبار أثبت السلوك (`original-suspended access=1 roles=1`)، لكن الإصلاح خالف عقدين قائمين ومختبرين:
- `test/native-permission-http-readonly.test.mjs` يتوقع `imported_scope_count=6` (صار 4).
- `test/native-role-revocation-readonly.test.mjs`: «inactive imported members remain visible and revocable».

أُعيد الملف بحالته (`git checkout --`). السلوك الحالي قرار نطاق موثّق لا عيب كود.

## التحقق النهائي
`npm run build` = 0، `npm run lint` = 0، حراس R74 = 3/3، الحزمة الكاملة = 990/990. بوابات: تدقيق ناجح، معاينة 40 مانعًا، إنتاج 90 مخالفة. الإغلاق 0/40، الاعتماد الإنتاجي 15/64.

## التالي
الحالة المتبقية في `native-permission-reconcile-state.ts:14` (قراءة الحالة تُنفَّذ داخل `BEGIN IMMEDIATE` بالفعل عبر `native-permission-reconciliation.ts:32-40`) تحتاج مراجعة مستقلة للتأكد من عدم وجود قراءة سابقة للمعاملة في المسار الكامل، ثم `LEGACY-R23-03`.
