# مصالحة البنود الأربعين — R66

التصنيف أولي، والملفات مرتبطة فقط إذا حددها السجل أو الإصلاح. [السجل المفصل](RECONCILIATION.json).

| البند | العنوان | الأولوية | الحالة | العائق الغالب |
|---|---|---|---|---|
| PCM-AUTH-01 | تشخيص وإصلاح فشل بصمة المالك على Android المبلّغ من الهاتف | P0 | PARTIAL_VERIFIED_ACCEPTANCE_OPEN | قبول جهاز أو Android |
| PCM-AUTH-02 | التسجيل المحلي لعميل على Android وظهوره وإعادة دخوله دون حقول مفاتيح | P0 | PARTIAL_VERIFIED_ACCEPTANCE_OPEN | قبول جهاز أو Android |
| PCM-CHAT-01 | قبول حقيقي للدردشة المحلية ثم بين جهازين عبر الخادم القائم | P0 | PARTIAL_VERIFIED_ACCEPTANCE_OPEN | متطلب بنية تحتية |
| PCM-AST-02 | قبول المساعد المحلي والمتصل والشخصيات والخصوصية والصلاحيات | P0 | PARTIAL_VERIFIED_ACCEPTANCE_OPEN | اختبار غير منفذ |
| PCM-QA-01 | مصفوفة قبول يدوي وبصري وآلي على المصدر نفسه | P0 | OPEN_SOFTWARE | اختبار غير منفذ |
| PCM-SEC-01 | مراجعة أمنية وتراخيص وخصوصية وتشغيل قبل الإنتاج | P0 | PARTIAL_VERIFIED_ACCEPTANCE_OPEN | متطلب بنية تحتية |
| LEGACY-R23-01 | قبول واجهة المساعد وحسابي وعزل العميل بعد الاستلام على مرشح حديث | P0 | RECONCILE_REMAINING_SCOPE | اختبار غير منفذ |
| LEGACY-R23-02 | قبول دورة الموافقة والتعيين والتجهيز والشحن والتحصيل من شاشاتها الأصلية | P0 | RECONCILE_REMAINING_SCOPE | اختبار غير منفذ |
| LEGACY-R23-03 | إكمال عقد طلب إرجاع موحد للخادم وربط المراجعة بمستند المرتجع القائم | P0 | RECONCILE_REMAINING_SCOPE | فجوة برمجية قابلة للإصلاح |
| LEGACY-R23-05 | إكمال عضوية العميل وهوية الحساب الآمنة وإشعار الحسابين ومشغل اعتماد التحصيل | P0 | RECONCILE_REMAINING_SCOPE | فجوة برمجية قابلة للإصلاح |
| LEGACY-R23-06 | إكمال دورة إدارة العملاء العامة والحظر والأرشفة والمزايا وتقارير العميل المحدد | P0 | RECONCILE_REMAINING_SCOPE | فجوة برمجية قابلة للإصلاح |
| LEGACY-R23-07 | قبول منح وسحب الدورين المحدودين وإكمال مسار الزائر عبر الخادم | P0 | RECONCILE_REMAINING_SCOPE | اختبار غير منفذ |
| LEGACY-R23-08 | استكمال ربط Server/Client/Standalone/Sync من السورس الواحد دون إعادة تصميم المعمارية | P0 | RECONCILE_REMAINING_SCOPE | قرار معماري |
| LEGACY-R23-09 | تغليف ودمج الخادم المحلي المجاني ومعرفه وربط الأطراف | P0 | RECONCILE_REMAINING_SCOPE | متطلب بنية تحتية |
| LEGACY-R23-10 | فرض صلاحيات الجهاز والمستخدم من سلطة الخادم مع نفس نسخة التطبيق للمالك والأطراف | P0 | RECONCILE_REMAINING_SCOPE | فجوة برمجية قابلة للإصلاح |
| LEGACY-R23-11 | اختبار تكامل محلي تقني متعدد الجلسات والتعارض والعودة دون إنترنت | P0 | RECONCILE_REMAINING_SCOPE | متطلب بنية تحتية |
| LEGACY-R23-12 | اعتماد اتصال الويب HTTPS بخادم المالك المحلي واختيار الاستضافة عملياً | P0 | RECONCILE_REMAINING_SCOPE | متطلب بنية تحتية |
| LEGACY-R23-13 | اختبار شراء فعلي من العميل ووصوله للخادم وانعكاس التغيير والمزامنة | P0 | RECONCILE_REMAINING_SCOPE | متطلب بنية تحتية |
| LEGACY-R23-14 | بناء مرشحي V26 وعميل خفيف ونشرهما دون المساس بـ V25 | P1 | RECONCILE_REMAINING_SCOPE | نطاق يحتاج اعتماداً |
| LEGACY-R23-15 | قياس الأداء والمتزامن وقبول أجهزة ووسائط وإشعارات ونسخ وطباعة | P1 | RECONCILE_REMAINING_SCOPE | قبول جهاز أو Android |
| LEGACY-R23-16 | تقرير جاهزية إنتاجية نهائي قائم على الأدلة والمانعات | P0 | RECONCILE_REMAINING_SCOPE | نطاق يحتاج اعتماداً |
| LEGACY-SMART-ID-P1 | Identity Bridge عبر العقود القائمة: الهاتف دون بريد، عزل أرقام التواصل ومعرفات الدخول | P0 | RECONCILE_REMAINING_SCOPE | فجوة برمجية قابلة للإصلاح |
| LEGACY-SMART-ID-P2 | مفاتيح أجهزة محمية بواجهات Android/iOS البيومترية وتوقيع تحديات خادمية | P0 | RECONCILE_REMAINING_SCOPE | قرار معماري |
| LEGACY-SMART-ID-P3 | ربط الأجهزة والجلسات والمزامنة وإلغاء الثقة | P0 | RECONCILE_REMAINING_SCOPE | فجوة برمجية قابلة للإصلاح |
| LEGACY-SMART-ID-P4 | الموافقات الموقعة على الطلب والتفاصيل والاستلام والإجراءات الحساسة | P0 | RECONCILE_REMAINING_SCOPE | فجوة برمجية قابلة للإصلاح |
| LEGACY-SMART-ID-P5 | Passkeys واستعادة الحساب متعدد الأجهزة | P0 | RECONCILE_REMAINING_SCOPE | قرار معماري |
| LEGACY-UENTRY-LOGIN | توحيد الدخول وطلب التسجيل والاسترداد دون كشف دليل الشركات | P0 | RECONCILE_REMAINING_SCOPE | فجوة برمجية قابلة للإصلاح |
| LEGACY-UENTRY-REGISTRATION | تسجيل العميل وطلبات تاجر/وكيل بمستندات وموافقة دون منح دور من الواجهة | P0 | RECONCILE_REMAINING_SCOPE | فجوة برمجية قابلة للإصلاح |
| LEGACY-UENTRY-ASSISTANT | أربع شخصيات محلية وحالاتها وزر عائم مرن محفوظ لكل مستخدم/جهاز | P0 | RECONCILE_REMAINING_SCOPE | فجوة برمجية قابلة للإصلاح |
| LEGACY-UENTRY-WEB-ACCEPTANCE | قبول الرحلة الفعلية ثم تحديث الويب دون بناء إنتاجي أو نشر متاجر قبل موافقة مستقلة | P0 | RECONCILE_REMAINING_SCOPE | اختبار غير منفذ |
| LEGACY-R23-PRODUCT-COPY | تنظيف النصوص المرئية والشروح البرمجية من الواجهات دون تغيير الصلاحيات أو إخفاء التحذيرات المهمة | P0 | RECONCILE_REMAINING_SCOPE | فجوة برمجية قابلة للإصلاح |
| LEGACY-R23-CHAT-REFERRAL-REWARDS | مكافآت إحالة وتسويق عبر الدردشة برصيد خصم من سياسة إدارية مؤرخة قابلة للتعطيل | P1 | RECONCILE_REMAINING_SCOPE | نطاق يحتاج اعتماداً |
| LEGACY-P0-NATIVE-ANDROID | قبول تشغيل JNI وSQLite والخدمة الأصلية على Android | P0 | RECONCILE_REMAINING_SCOPE | قبول جهاز أو Android |
| LEGACY-P0-NATIVE-IOS | تكامل مشغل iOS وقبول دورة حياته ضمن نطاق iOS السابق | P0 | RECONCILE_REMAINING_SCOPE | قبول جهاز أو Android |
| LEGACY-P0-AUTHORITY | ربط هوية Argon2 والبيانات المحلية الحالية بسلطة الخادم | P0 | RECONCILE_REMAINING_SCOPE | قرار معماري |
| LEGACY-P0-LAN | اقتران LAN وTLS واكتشاف موثوق واستعادة الاتصال | P0 | RECONCILE_REMAINING_SCOPE | متطلب بنية تحتية |
| LEGACY-P0-FULL-DOMAIN | التغذية الشاملة والتعارضات عبر المسارات الأصلية | P0 | RECONCILE_REMAINING_SCOPE | قرار معماري |
| LEGACY-P0-BUSINESS-UI | دورة عميل وموافقة وشحن واستلام وتحصيل وإرجاع من الواجهة | P0 | RECONCILE_REMAINING_SCOPE | اختبار غير منفذ |
| LEGACY-P0-PRODUCTION | بناء مطابق وقبول نشر ونسخ واستعادة وأجهزة واعتماد المالك | P0 | RECONCILE_REMAINING_SCOPE | نطاق يحتاج اعتماداً |
| LEGACY-SIGNED-CANDIDATES | تغليف APK وAAB وWindows والخادم المجاني وWeb وLinux من مصدر واحد | P1 | RECONCILE_REMAINING_SCOPE | نطاق يحتاج اعتماداً |
