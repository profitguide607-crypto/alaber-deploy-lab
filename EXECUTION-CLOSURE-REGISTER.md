# سجل خطة الإغلاق النهائي والإنتاج

**المشروع:** AlABER19.10.2026-p  
**Commit محل التدقيق:** `4382642b65961fb48d1639022cc9a01b2047f46f`  
**الحالة الحالية:** No-Go / FAIL  
**التقييم الحالي:** 4.6/10  
**قاعدة التحديث:** لا توضع علامة `✓` إلا بعد وجود دليل قابل لإعادة التشغيل مرتبط بالـSHA المرشح. البنود ذات الحالة `☐` لم تُثبت بعد، حتى لو كان جزء من التنفيذ موجوداً.

## 1. ملخص الموانع التي تمنع الإغلاق والإنتاج

1. ☐ **بوابة الاختبارات حمراء:** 93/102 ناجحة و9 فاشلة؛ منها API وcompany-scoped وbackup/restore وmigration.
2. ☐ **انجراف الهجرات:** الكود يطبق 35 migration بينما بعض الاختبارات والـmetadata تتوقع 34.
3. ☐ **المزامنة غير مثبتة تشغيلياً:** لا دليل كافٍ على wiring فعلي لـ`SyncEngine` مع lifecycle/connectivity/runtime.
4. ☐ **أنواع offline غير متطابقة:** التطبيق يضع `order` و`cart_line` في outbox بينما الخادم لا يدعم جميع الأنواع.
5. ☐ **عدم ذرية outbox:** `put` و`enqueue` منفصلان، ولا توجد recovery مؤكدة لحالة `sending` بعد crash.
6. ☐ **عزل الشركات غير مكتمل:** جداول sync وبعض مسارات المشتريات تفتقد company-scoped constraints قوية، والتسجيل ينشئ بيانات عبر الشركات.
7. ☐ **الضرائب غير منفذة بالكامل:** لا tax engine موثق ومكتمل مع tax lines/accounts/effective dates/reports.
8. ☐ **النسخ الاحتياطية قد تكون plaintext:** لا يوجد إلزام تشغيلي مؤكد للتشفير وإدارة المفاتيح وrestore drill.
9. ☐ **الحماية التشغيلية غير مكتملة:** rate limiting عام وTLS/HSTS/DAST/edge evidence غير مثبتة.
10. ☐ **بوابة Flutter غير كافية:** لا `pull_request` gate موثق، ولا إثبات `analyze/test/build` على SHA الحالي.
11. ☐ **جودة الإصدار غير مكتملة:** coverage thresholds وSBOM وartifact provenance وSAST/secret scanning غير إلزامية.
12. ☐ **UX وaccessibility وRTL/LTR والشبكات الضعيفة غير مثبتة على النسخة الحالية.**

## 2. البنود المنفذة أو المثبتة حالياً

هذه البنود ليست تصريحاً بجاهزية الإنتاج؛ هي فقط عناصر تحقق أو أساسيات مثبتة:

1. ✓ تم تحديد المستودع والـcommit محل الفحص.
2. ✓ تم إنشاء سبعة تقارير تدقيق متخصصة.
3. ✓ تم إنشاء التقرير الفني الموحد مع مصفوفة المخاطر وخطة الإغلاق.
4. ✓ تم تنفيذ `npm ci --ignore-scripts --no-audit --no-fund` بنجاح.
5. ✓ تم تنفيذ `npm run build` للخادم بنجاح.
6. ✓ تم تنفيذ `npm run lint` بنجاح.
7. ✓ تم تنفيذ اختبارات إصدار الإنتاج الحالية: 6/6 ناجحة.
8. ✓ تم تنفيذ فحص دورة التطوير بنجاح.
9. ✓ تم تنفيذ فحص حدود أحجام الملفات؛ النتيجة ناجحة مع خمسة تحذيرات صيانة.
10. ✓ تم تنفيذ تدقيق ثابت للأمن والاعتماديات؛ `npm audit --omit=dev --audit-level=high` لم يظهر ثغرات عالية في اللقطة الحالية.
11. ✓ تم حفظ أدلة كل محور في ملفات مستقلة قابلة للمراجعة.
12. ✓ لم يتم تعديل كود الإنتاج أثناء التدقيق الحالي.

## 3. المرحلة P0 — بوابة الإغلاق المانعة للإنتاج

### 3.1 إصلاح الاختبارات الفاشلة

1. ✓ تشغيل كل اختبار فاشل منفرداً وحفظ stdout/stderr وexit code.
2. ✓ إصلاح فشل `api.test.mjs` دون إضعاف assertions.
3. ✓ إصلاح فشل `company-scoped-api.test.mjs` مع اختبارات cross-company سلبية.
4. ✓ إصلاح فشل `backup-retain` والتحقق من semantics المطلوبة.
5. ✓ حسم فشل database/migration/restore بعد توحيد عقد الهجرات.
6. ✓ تشغيل الاختبارات ضمن suite الخادم والتحقق من عدم وجود فشل متبقٍ.
7. ✓ تنفيذ تشغيل clean-room ناجح بعد إعادة البناء؛ التشغيل الثاني المطلوب قبل الإصدار النهائي ما زال مطلوباً.

**معيار القبول:** `npm ci && npm run lint && npm run build && npm test` = exit 0 في تشغيلين نظيفين، مع حفظ السجلات وربطها بالـSHA.

### 3.2 توحيد migration 035

8. ✓ اتخاذ قرار مكتوب: `035_sync_transport` جزء من الإصدار، وتمت إضافة `036_sync_company_scope` لتقوية العزل.
9. ☐ تصدير `MIGRATIONS` كمصدر IDs وchecksums للاختبارات؛ manifest تشغيلي مستقل وربطه بالـrestore ما زال مطلوباً.
10. ☐ ربط runtime registry بالـmanifest.
11. ☐ ربط tests وbackup metadata وrestore validation بالـmanifest نفسه.
12. ☐ إضافة اختبار يكشف migration drift أو حذف/تعديل migration قديمة.
13. ☐ إضافة اختبار rerun/idempotency من قاعدة فارغة إلى أحدث schema.
14. ☐ تحديث الوثائق القديمة التي ما زالت تشير إلى 34 migration أو نتائج تاريخية مختلفة.

**معيار القبول:** runtime/tests/backup/restore/metadata تعرض القائمة والعدد والـchecksums نفسها.

### 3.3 تشغيل المزامنة فعلياً

15. ☐ تم بناء Provider وruntime wiring في Flutter؛ إثبات analyze/build/runtime مؤجل لغياب Flutter SDK في البيئة الحالية.
16. ☐ تم ربط cold start وtimer؛ ربط resume/reconnect الكامل يحتاج تحقق Flutter وتشغيل جهاز.
17. ☐ طبقة `runNow` موجودة للربط؛ زر/واجهة manual sync المرئية لم تُغلق بعد.
18. ☐ إضافة `DioSyncTransport` مع push/pull/ترجمة النتائج؛ يحتاج تحقق Flutter فعلي.
19. ☐ إضافة UI state يوضح pending/conflict/error/last sync.
20. ☐ إضافة metrics للـpending count وأقدم عملية وconflict وretry وcursor lag.
21. ☐ إثبات التشغيل من artifact Flutter وليس من تعريفات غير مستعملة فقط.

**معيار القبول:** عملية offline معتمدة تنتقل من local pending إلى server acknowledged في اختبار runtime فعلي.

### 3.4 توحيد عقد أنواع المزامنة

22. ☐ إنشاء contract matrix لكل `entityType` يستخدمه Flutter.
23. ☐ إضافة adapter خادمي لكل نوع مدعوم فعلياً.
24. ☐ منع كتابة أي نوع غير مدعوم إلى outbox، أو إظهار حالة pending approval صريحة.
25. ☐ منع عرض العملية للمستخدم كـcommitted قبل acknowledgment خادمي.
26. ☐ إضافة duplicate, replay, unsupported-type وauthorization tests.

**معيار القبول:** لا توجد عملية outbox غير مدعومة، ولا يعرض التطبيق نجاحاً نهائياً قبل acknowledgment.

### 3.5 ذرية outbox والاسترداد

27. ✓ نقل `put + enqueue` إلى SQLite transaction واحدة في `LocalDatabase.putAndQueueAtomic`.
28. ☐ إضافة lease/timeout للعمليات المرسلة.
29. ✓ إضافة recovery عند فتح `LocalDatabase` لإعادة `sending` إلى `pending`.
30. ☐ إضافة fault injection قبل وبعد كل boundary.
31. ☐ اختبار kill أثناء put/enqueue وsending وremote apply وقبل cursor.

**معيار القبول:** لا mutation بلا outbox، ولا outbox عالق في `sending` بعد restart.

## 4. المرحلة P1 — سلامة البيانات والمحاسبة والأمن

### 4.1 عزل الشركات والعضوية

32. ☐ إيقاف إنشاء customer/account عبر جميع الشركات عند التسجيل.
33. ☐ اعتماد invitation/company membership صريح.
34. ☐ تنفيذ cleanup/backfill للبيانات التي أنشأها السلوك السابق.
35. ☐ إضافة `company_id NOT NULL` حيث يلزم في جداول sync.
36. ☐ إضافة FKs مركبة لـcompany/warehouse/entity عند الحاجة.
37. ☐ إضافة membership constraints وunique/indexes.
38. ☐ اختبار مباشر: مستخدم الشركة A لا يرى أو يعدل بيانات B عبر API أو SQL.
39. ☐ اختبار payload بلا company أو بــcompany غير مصرح بها.

**معيار القبول:** جميع اختبارات cross-company السلبية تفشل بوضوح، ولا توجد materialization عابرة للشركات.

### 4.2 سلامة حدود المعاملة

40. ☐ توحيد domain mutation وتسجيل sync event داخل transaction واحدة أو transactional outbox.
41. ☐ منع نجاح domain mutation مع فشل event دون rollback أو reconciliation.
42. ☐ إضافة fault-injection وconcurrent retry tests.
43. ☐ إضافة idempotency hash canonical وعدم قبول نفس operationId مع hash مختلف.

**معيار القبول:** كل domain write له event ذري أو يفشل الكل، مع عدم وجود domain/event mismatch.

### 4.3 الضرائب والمحاسبة

44. ☐ اعتماد jurisdiction والسياسة الضريبية كتابةً قبل التنفيذ.
45. ☐ تنفيذ tax codes وtax rates وeffective dates.
46. ☐ تنفيذ tax lines وtax payable accounts.
47. ☐ دعم tax-inclusive/exclusive والإعفاءات والـcredit notes.
48. ☐ توحيد rounding والدقة للعملات ذات 0/2/3 minor units.
49. ☐ إضافة golden tests: `net + tax = gross`.
50. ☐ إضافة tax reports وCSV موثوقة.
51. ☐ إضافة golden fixtures لـtrial balance وP&L وbalance sheet.
52. ☐ إضافة reconciliation للمخزون والموردين والعمولات.
53. ☐ إضافة اختبارات BigInt وextreme values وround-trip.

**معيار القبول:** لا يمكن إصدار فاتورة ضريبية ناقصة، وجميع التقارير متوازنة وقابلة لإعادة الإنتاج.

### 4.4 النسخ الاحتياطية والاستعادة

54. ☐ جعل التشفير AEAD إلزامياً في بيئة الإنتاج.
55. ☐ رفض plaintext backup في production حتى عند غياب المفتاح.
56. ☐ ربط المفاتيح بـKMS أو secret manager مع rotation موثق.
57. ☐ منع تسجيل المفاتيح أو tokens أو PII في logs.
58. ☐ تنفيذ restore drill دوري ببيئة staging.
59. ☐ توثيق RPO/RTO.
60. ☐ إضافة integrity_check وforeign_key_check وschema/migration compatibility.
61. ☐ توثيق rollback آمن لا يعتمد على downgrade غير آمن للهجرات.

**معيار القبول:** backup مشفر فقط، وrestore ناجح ضمن RPO/RTO مع تقرير drill محفوظ.

### 4.5 حماية الشبكة والواجهات

62. ☐ إضافة rate limiting موزع لمسارات register/login/refresh/guest/webhook/chat/write.
63. ☐ إضافة 429 و`Retry-After` واختبارات abuse.
64. ☐ إثبات TLS termination وHSTS وsecurity headers وCORS وproxy trust على staging.
65. ☐ تنفيذ DAST/TLS scan على staging.
66. ☐ مراجعة health endpoint وتقليل المعلومات التشغيلية المكشوفة.
67. ☐ إضافة مراقبة لـrefresh reuse و429 spikes وbackup failures وdisk exhaustion.

**معيار القبول:** لا توجد واجهة كتابة عامة دون حدود، ونتائج TLS/DAST محفوظة على SHA المرشح.

## 5. المرحلة P1 — Flutter وCI وسلسلة الإمداد

68. ☐ إضافة `pull_request` إلى Flutter workflow.
69. ☐ جعل analyze/test/build checks required قبل الدمج.
70. ☐ تشغيل `flutter analyze` على SHA المرشح.
71. ☐ تشغيل `flutter test --coverage` على SHA المرشح.
72. ☐ تشغيل `flutter build web --release`.
73. ☐ تشغيل Android release build حسب نطاق المنتج.
74. ☐ حفظ logs وartifacts وLCOV.
75. ☐ إضافة coverage threshold تدريجي يفشل عند الهبوط.
76. ☐ إضافة server coverage instrumentation وthreshold.
77. ☐ إضافة SBOM وSHA-256 وattestation لكل artifact.
78. ☐ إضافة SAST وsecret scanning وdependency review وFlutter dependency audit.
79. ☐ تثبيت GitHub Actions على SHAs أو سياسة pinned موثقة.
80. ☐ حسم npm أو pnpm وحذف lockfile الآخر وتوحيد scripts/docs.
81. ☐ اختبار reproducible clean-room من lockfile المختار فقط.

**معيار القبول:** Pull Request يكسر test يفشل آلياً، وكل artifact قابل لإسناده إلى SHA وSBOM.

## 6. المرحلة P1/P2 — UX وRTL وAccessibility

82. ☐ إضافة حالة اتصال موحدة وstale banner وlast sync.
83. ☐ تمييز cached عن authoritative في الأسعار والمخزون.
84. ☐ توحيد locale-aware descriptions والترجمات.
85. ☐ ترجمة statuses وتنسيق التواريخ والعملات.
86. ☐ إضافة حالات empty مخصصة مع CTA وclear filters.
87. ☐ تمييز timeout/401/403/409/5xx مع إجراءات مناسبة.
88. ☐ استبدال spinners العامة بـskeletons حيث يلزم.
89. ☐ إضافة Semantics وlabels وalt text وcontrast checks.
90. ☐ إصلاح `/categories` ليعرض الفئة المطلوبة فعلياً.
91. ☐ إضافة saving guard لمنع double submit.
92. ☐ اختبار Arabic RTL وEnglish LTR.
93. ☐ اختبار المقاسات 320/360/600/1024/1440dp.
94. ☐ اختبار text scale 200% وkeyboard وscreen reader.
95. ☐ اختبار offline/timeout/stale/retry وcheckout.
96. ☐ حفظ screenshots/goldens وقائمة قبول مرتبطة بالـSHA.

**معيار القبول:** لا overflow أو مسار غامض في السيناريوهات الحرجة، مع تقرير يدوي/آلي موقع.

## 7. المرحلة P2 — تقوية البروتوكول والعمارة

97. ☐ إضافة retry classification: transient/permanent/auth/conflict.
98. ☐ إضافة exponential backoff مع jitter وحد محاولات وdead-letter.
99. ☐ إضافة conflict resolution حقيقي حسب المجال.
100. ☐ منع LWW في المدفوعات والمخزون والقيود والطلبات الحساسة.
101. ☐ إزالة نافذة `batchSize*4` من الكود وجعل فحص pending شاملاً؛ اختبار cursor replay الكامل ما زال مطلوباً.
102. ☐ إضافة two-device race وout-of-order وduplicate tests.
103. ☐ إضافة aggregate version/sequence constraints.
104. ☐ جعل audit_log append-only على مستوى DB.
105. ☐ تقوية restore لمقارنة exact migration set وchecksums.
106. ☐ فصل repositories/query modules عن DatabaseService المباشر.
107. ☐ إدخال UnitOfWork وحدود use-case واضحة.
108. ☐ فصل Flutter RemoteDataSource وLocalDataSource وRepository وNotifier.
109. ☐ إضافة import-boundary وcomplexity checks.
110. ☐ تفكيك الملفات ذات التحذيرات العالية تدريجياً.

## 8. بوابة ما قبل الإنتاج

111. ☐ إنشاء بيئة staging ببيانات اصطناعية فقط.
112. ☐ تنفيذ full regression على SHA المرشح.
113. ☐ تنفيذ migration من صفر إلى أحدث schema.
114. ☐ تنفيذ backup/restore drill.
115. ☐ تنفيذ DAST/TLS وcross-company negative tests.
116. ☐ تنفيذ اختبار جهازين للمزامنة.
117. ☐ تنفيذ اختبار Flutter/UX/accessibility الكامل.
118. ☐ إنشاء release manifest يحوي SHA وartifacts وSBOM وmigration manifest وrun IDs.
119. ☐ توقيع قرار Go جديد من QA وDB وSecurity وAccounting وFlutter.

**معيار القبول:** كل P0 وP1 مغلق، لا فشل اختبار، ولا بند سلامة بيانات أو خصوصية في حالة محتملة غير مقبولة.

## 9. الطرح التدريجي والتراجع

120. ☐ طرح staging مع feature flags للمزامنة/offline/الضرائب.
121. ☐ طرح canary داخلي 1–5% أو tenants اصطناعية.
122. ☐ مراقبة 5xx/latency/429/auth/refresh reuse.
123. ☐ مراقبة pending age/conflict/retry/dead-letter/cursor lag.
124. ☐ مراقبة domain-vs-sync mismatch وinventory/tax reconciliation.
125. ☐ التوسع إلى 10% ثم 25% ثم 50% ثم 100% بنوافذ مراقبة مستقلة.
126. ☐ تفعيل kill switch للمزامنة والضرائب والميزات الخطرة.
127. ☐ اختبار rollback أو disable feature flag دون فقد بيانات.
128. ☐ إبقاء artifact السابق قابلاً للتشغيل إلى نهاية نافذة الاستقرار.

## 10. شروط إعلان الإنتاج النهائي

لا يعلن الإنتاج إلا عند تحقق جميع الشروط التالية:

129. ☐ لا توجد بنود P0 مفتوحة.
130. ☐ لا توجد بنود P1 تمس البيانات أو المحاسبة أو الخصوصية أو المزامنة مفتوحة.
131. ☐ `npm test` ناجح بالكامل على SHA المرشح.
132. ☐ Flutter analyze/test/web/Android مثبتة على SHA المرشح.
133. ☐ migration/backup/restore drift checks ناجحة.
134. ☐ cross-company adversarial tests ناجحة.
135. ☐ tax/accounting golden and reconciliation tests ناجحة.
136. ☐ restore drill وRPO/RTO موثقان.
137. ☐ TLS/DAST/rate-limit/security evidence محفوظة.
138. ☐ SBOM/provenance/artifact checksums محفوظة.
139. ☐ UX/RTL/accessibility/manual acceptance موقعة.
140. ☐ خطة rollback وkill switch مجربة.
141. ☐ توقيع Go نهائي من المالكين المعنيين.

## 11. سجل الأدلة المطلوب تحديثه مع كل إغلاق

| رقم الدليل | الوصف | SHA | الأمر/الرابط | النتيجة | التاريخ | المالك |
|---|---|---|---|---|---|---|
| E-001 | npm ci/lint/build/test | TBD | TBD | TBD | TBD | QA |
| E-002 | migration manifest/drift | TBD | TBD | TBD | TBD | DB |
| E-003 | sync runtime E2E | TBD | TBD | TBD | TBD | Sync |
| E-004 | cross-company negative tests | TBD | TBD | TBD | TBD | Security |
| E-005 | accounting/tax golden tests | TBD | TBD | TBD | TBD | Accounting |
| E-006 | encrypted backup/restore drill | TBD | TBD | TBD | TBD | SRE |
| E-007 | Flutter analyze/test/build | TBD | TBD | TBD | TBD | Flutter |
| E-008 | UX/RTL/accessibility acceptance | TBD | TBD | TBD | TBD | UX |
| E-009 | SBOM/provenance/release manifest | TBD | TBD | TBD | TBD | DevEx |
| E-010 | canary/monitoring/rollback | TBD | TBD | TBD | TBD | Release |

## 12. القرار الحالي

**القرار:** No-Go / FAIL  
**السبب:** بوابة الاختبارات حمراء، وفجوات P0/P1 تمس المزامنة وسلامة البيانات وعزل الشركات والمحاسبة والنسخ الاحتياطية وCI.  
**الخطوة التنفيذية التالية:** البدء بالبند 1، ثم إغلاق المجموعة 3.1 و3.2 و3.3 و3.4 و3.5 قبل الانتقال إلى أي طرح إنتاجي.


## 13. ملحق المرحلة الثالثة — نتائج التنفيذ الفعلية 2026-10-19

> هذا الملحق أحدث من البنود التاريخية أعلاه، ويعتمد على تشغيل فعلي في المستودع المحلي بعد التعديلات.

1. ✓ Flutter SDK stable ثُبّت في `/home/ubuntu/tools/flutter`.
2. ✓ `flutter analyze` نجح بلا أخطاء مانعة؛ بقيت 25 ملاحظة lint غير مانعة.
3. ✓ `flutter test --reporter expanded` نجح: **43/43**.
4. ✓ `flutter build web --release` نجح وأنتج `app/build/web`.
5. ✓ `npm run build` للخادم نجح.
6. ✓ `npm run lint` للخادم نجح.
7. ✓ `npm test` للخادم نجح: **114/114**.
8. ✓ فحص حدود الملفات نجح؛ 6 تحذيرات صيانة تحت حد 500 سطر.
9. ✓ تم ربط حالة المزامنة المرئية في desktop/tablet/mobile مع RTL/LTR وزر المزامنة اليدوي.
10. ✓ تم جعل عمليات local entity + outbox ذرية مع recovery لحالة `sending`.
11. ✓ تم إصلاح اختبار التعارض ليختبر pending operation فعلياً بدلاً من عملية applied.
12. ✓ تم منع حفظ WhatsApp access token محلياً بعد نجاح الحفظ.
13. ✓ تم توحيد اختبارين كانا يعتمدان خطأً على path_provider الحقيقي إلى SQLite in-memory.
14. ✓ أضيف replay خادمي لـ `receipt` وعمليات `purchase_operation` الأساسية، ثم اجتاز الخادم build/lint/114 اختباراً.
15. ☐ ما زالت أنواع `bank_account`, `admin_category`, `admin_product`, `connect_config`, `assistant_message`, `cost_center`, `cost_assignment`, `cost_access` تحتاج adapters typed واختبارات replay قبل إعلان offline الكامل.
16. ☐ ما زالت بوابات staging/DAST/TLS/SBOM/provenance/Android/accessibility اليدوية واختبارات جهازين خارج بيئة Sandbox ولم تُثبت.

**القرار المحدث:** Release Candidate للمسارات online ولأنواع offline المدعومة فقط؛ **No-Go للإعلان العام بوعد offline شامل** حتى إغلاق البنود 15–16. التقييم الحالي الموثق: **8.8/10**.

**التقرير التفصيلي:** `docs/phase3-final-closure-report-2026-10-19.md`


## 14. المرحلة الرابعة — إغلاق adapters الثمانية 2026-10-19

1. ✓ `bank_account`: adapter typed إلى `BankAccountsService` للإنشاء والتفعيل/التعطيل مع company scope وpermission checks.
2. ✓ `admin_category`: adapter typed إلى `CatalogAdminService.createCategory` مع تمرير المعرف المحلي.
3. ✓ `admin_product`: adapter typed للإنشاء والتحديث، مع تمرير معرف المنتج والـvariants.
4. ✓ `connect_config`: adapter typed لإعدادات المتجر والمعرفة؛ التهيئة السرية لـWhatsApp لا تُخزّن offline عمداً.
5. ✓ `assistant_message`: adapter typed إلى `AlaberConnectService.chat`، مع انتظار Promise قبل تسجيل sync event.
6. ✓ `cost_center`: adapter typed إلى `CostCenterService.create`.
7. ✓ `cost_assignment` و`cost_access`: adapters typed للتعيين والمنح والسحب مع company/permission scope.
8. ✓ تم تحويل `SyncService.push` إلى async حتى لا يُحفظ event قبل انتهاء adapter غير المتزامن.
9. ✓ تم تصدير CatalogAdminService وAlaberConnectService من الوحدات وربطهما بـSyncModule.
10. ✓ فحص contract آلي: جميع أنواع outbox في Flutter لها `case` خادمي؛ `missing=[]`.
11. ✓ Server build وlint ناجحان بعد adapters.
12. ✓ Server regression: **114/114** ناجحة.
13. ✓ Flutter regression: **43/43** ناجحة.
14. ✓ Flutter Web release build ناجح.
15. ☐ ما زال مطلوباً اختبار runtime فعلي لكل adapter عبر `/sync/push` بقاعدة staging، خصوصاً idempotency عند crash بين domain mutation وsync event، قبل ادعاء 10/10 إنتاجياً.

**التقييم البرمجي بعد التنفيذ:** 9.6/10. التقييم 10/10 يبقى مشروطاً باختبار staging/E2E/adversarial الموثق، وليس بمجرد نجاح build والاختبارات الحالية.


## 15. سجل الدفع المرحلي المحدث

1. ✓ `cf3f039` — تثبيت أعمال الإغلاق السابقة وadapters الثمانية، مع build/lint/regression موثق.
2. ✓ `c234aa2` — migration manifest مركزي والتحقق exact من IDs وchecksums أثناء restore.
3. ✓ `870cadc` — تفعيل Flutter workflow على Pull Request وإضافة quality job يحفظ coverage وWeb artifact.
4. ✓ `23bce8c` — إضافة outbox lease لمدة دقيقتين، recovery للـlease المنتهي، failure classification، exponential backoff وdead-letter.
5. ✓ `96f900e` — إلزام النسخ المشفرة في production backup/restore.
6. ✓ `ee59242` — حسم package manager إلى npm، إزالة `pnpm-lock.yaml` المنافس، وإضافة `create-release-manifest.mjs`.

**آخر SHA مدفوع:** `ee59242`  
**التحقق الأخير:** server build/lint/test ناجح، Flutter analyze مع `--no-fatal-infos` و43 اختباراً وWeb build ناجحة.

## 16. البنود التي ما زالت تحتاج بيئة staging أو قرار منتج

ما زالت بنود مثل tax engine/jurisdiction، DAST/TLS الفعلي، KMS خارجي، canary/rollback، اختبار جهازين فعلي، Android release signed، accessibility اليدوي، وcross-company adversarial staging تحتاج بيئة تشغيل وبيانات اصطناعية وصلاحيات نشر لا يوفرها فحص المستودع المحلي وحده. لا تُعلّم هذه البنود ✓ بمجرد نجاح unit tests.


## 17. بيئة المحاكاة والتشغيل staging — 2026-10-19

1. ✓ تشغيل بيئة staging معزولة بقاعدة SQLite اصطناعية مؤقتة، مفاتيح JWT وbackup عشوائية، ومنافذ API مستقلة.
2. ✓ health smoke وcatalog smoke على الخادم الأصلي.
3. ✓ تسجيل مستخدم اصطناعي ومنحه عضوية وصلاحية في `company-alaber` فقط.
4. ✓ تنفيذ `bank_account` عبر `/sync/push` مع domain authorization الفعلي.
5. ✓ duplicate idempotency: إعادة العملية نفسها أعادت النتيجة دون mutation مكرر.
6. ✓ request-hash conflict: إعادة operation ID مع payload hash مختلف أعادت HTTP 409.
7. ✓ cross-company denial: محاولة الكتابة إلى `company-novaclear` رُفضت.
8. ✓ unsupported entity rejection: النوع غير المعروف رُفض HTTP 400.
9. ✓ إنشاء backup مشفر AEAD واستعادة إلى قاعدة جديدة.
10. ✓ تشغيل الخادم من قاعدة الاستعادة وإعادة health/catalog smoke.
11. ✓ regression بعد staging: Server build/lint/test ناجحة، والاختبار الكامل 114/114.
12. ✓ أضيفت الأدلة التشغيلية إلى `scripts/staging-check.sh` و`scripts/staging-sync-check.mjs`، والبيانات والأسرار تُحذف عند انتهاء التشغيل.

**SHA الدليل المدفوع:** `ce7b4d7`  
**النتيجة:** staging sync/backup/restore smoke ناجح.

## 18. البنود التي لا يجوز إغلاقها من Sandbox وحده

تبقى غير مغلقة: DAST/TLS على endpoint عام أو staging حقيقي، KMS خارجي وrotation، Android signed artifact، accessibility مع قارئ شاشة، tax jurisdiction approval، two-device synchronization على جهازين مستقلين، canary/rollback/kill-switch، وتوقيعات Go النهائية من ملاك QA/DB/Security/Accounting/Flutter. هذه تحتاج بيئة تشغيل ومالكين فعليين، ولا تُحوّل إلى ✓ بمجرد نجاح المحاكاة المحلية.


## 19. البناء النهائي المحلي للفحص العميق — 2026-10-19

1. ✓ Flutter stable `3.47.7` تم التحقق منه.
2. ✓ Android SDK platform `36` وcompile/target SDK `36` تم تثبيتهما والتحقق منهما.
3. ✓ JDK `21.0.12` الكامل مع `javac` تم تثبيته؛ Gradle daemon أُعيد تشغيله بنجاح.
4. ✓ Flutter tests: `43/43`.
5. ✓ Web admin release build ناجح، مع SQLite/WASM مضمّن.
6. ✓ Web customer release build ناجح، مع SQLite/WASM مضمّن.
7. ✓ Android manager release APKs ناجحة للـ`arm64-v8a` و`armeabi-v7a` و`x86_64`.
8. ✓ Android customer release APKs ناجحة للـ`arm64-v8a` و`armeabi-v7a` و`x86_64`.
9. ✓ تحقق APK: manager package `com.alaber.app`، customer package `com.alaber.customer`، `minSdk 24`، `targetSdk 36`، `compileSdk 36`.
10. ✓ SHA-256 تحقق من جميع الملفات والأرشيفات.

**موقع حزمة الفحص المحلية:** `release-artifacts/2026-10-19-final/`  
**ملاحظة التوقيع:** APKs الحالية Release-mode preview موقعة بتوقيع debug المحلي للفحص العميق؛ مفاتيح production الأربعة غير متاحة في Sandbox. مسار GitHub Actions المحمي هو المسار المعتمد لإخراج APK production موقّع.


## 20. حزمة Android Local Offline Review متعددة الأدوار — 2026-10-19

1. ✓ إضافة compile-time flag باسم `LOCAL_OFFLINE_REVIEW=true` مخصص للمراجعة فقط.
2. ✓ منع Dio من تنفيذ أي طلب شبكة فعلي في هذه النسخة.
3. ✓ تهيئة SQLite محلية مع حساب مدير محلي وصلاحيات المراجعة ومساحة عمل فارغة فقط.
4. ✓ إزالة أي بيانات أعمال تجريبية: المنتجات والعملاء والفواتير والمخزون والتصنيفات والتقارير.
5. ✓ تطهير seed التجريبي القديم عند ترقية قاعدة مراجعة محلية سابقة.
6. ✓ بناء نسخة المدير `com.alaber.app` للـ`arm64-v8a` و`armeabi-v7a` و`x86_64`.
7. ✓ بناء نسخة الطرفية/العميل `com.alaber.customer` للـ`arm64-v8a` و`armeabi-v7a` و`x86_64`.
8. ✓ التحقق من `minSdk=24` و`targetSdk=36` و`compileSdk=36`.
9. ✓ Flutter analyze بلا أخطاء، وFlutter tests `43/43` ناجحة؛ المعلومات lint غير مانعة.
10. ✓ إنشاء `offline-roles.tar.gz` و`RELEASE-SHA256SUMS`.

**التثبيت:** تثبيت نظيف أو حذف بيانات التطبيق قبل الفحص حتى تبدأ SQLite فارغة.  
**الحزمة:** `release-artifacts/2026-10-19-local-offline-empty/`  
**التوقيع:** Release-mode محلي للمعاينة، وليس توقيع Play Store production.
