# جرد المصدر قبل التنفيذ — مراحل 0–7 — 2026-10-17

**قاعدة المراجعة:** فحص المصدر، migrations، خدمات البيانات، اختبارات الخادم/Flutter، والتوجيه/الشاشات. لا يُعد وجود route أو شاشة وحده إثبات تكامل. الحالة هنا تصف المصدر عند `c576493f611fffef27552dbdfe2a13b0d154e6dc`، وليست حالة الإغلاق بعد التنفيذ.

## المرحلة 0 — بيئة ومعاينة

- **موجود ويحتاج إكمال:** `scripts/dev-bootstrap.sh` يثبت Node وFlutter ويضبط `.local` والبيئة بلا seed، لكنه لا يفحص Android SDK أو emulator ولا يختبر قابلية تكراره. `dev-up.sh` يبني الخادم وينتظر الصحة ويختبر 3 مسارات، ثم يشغل Flutter Web، لكن لا يملك lifecycle integration test؛ يسجل PID الأب دون التحقق من ملكيته عند الإيقاف، ولا يحد `curl` زمنياً. `dev-status.sh` لا يميز PID stale جيداً وقد يطبع health body.
- **موجود ومكتمل جزئياً:** `dev-check.sh` يشغل server lint/test وFlutter analyze/test/Web release. اختبار `responsive_shell_test.dart` يغطي 360/600/1024/1440 وRTL/LTR دون overflow في widget tests.
- **غير موجود:** Web route/screenshot harness أو goldens أو Android device/emulator tests. Android release signing الحالي debug، label=`app`، ولا توجد SDK/AVD scripts. metadata في `app/web/index.html` عامة.
- **القبول:** بناء Web وتشغيل route/console smoke بالمتصفح، ودورة lifecycle؛ Android فقط إذا توفر SDK وdevice حقيقيان. قاعدة المعاينة الحالية بلا seed، فلا تُختلق بيانات.

## المرحلة 1 — التشغيل المحلي وقاعدة البيانات

- **موجود ومكتمل:** مصدر الحقيقة SQLite في `server/src/database.service.ts`، 32 migration من 001 إلى 032، foreign keys، checksum SHA-256، transaction/rollback وhealth/integrity. SQLite Flutter في `app/lib/core/database/` cache وصفية فقط (native ApplicationSupport وWeb IndexedDB، TTL 15 دقيقة وstale حتى 7 أيام)، ولا تحفظ السعر أو المخزون ولا تنشئ طلباً رسمياً offline.
- **موجود ويحتاج إكمال:** نسخ SQLite المشفر والاحتفاظ واختبارات artifact موجودة؛ لا مسار restore تشغيلي atomic يفتح قاعدة مستعادة عبر الخدمة. `API_BASE_URL` الافتراضي localhost ولا يغطي Android emulator (`10.0.2.2`) أو جهاز LAN. اختبارات cache لا تثبت كل targets أو انقطاع mutations.
- **ممنوع افتراضه:** Offline write/sync، الاحتفاظ ببيانات شخصية، LAN/TLS، ومفتاح/جدولة/وجهة backup تحتاج سياسة وبيئة مالك.
- **القبول:** إقلاع/إعادة فتح قاعدة التطوير الحالية، migration/health، backup→restore→health مع التحقق من المصدر وعدم الكتابة فوقه؛ اختبار عدم وجود أثر محلي لمعاملة رسمية offline.

## المرحلة 2 — الأمن والصلاحيات والبناء

- **موجود ويحتاج إكمال:** `safePing` في `server/src/connect/alaber-connect.service.ts` يفحص HTTPS وDNS وكتلة خاصة محدودة، لكنه لا يغطي كافة special-use/mapped IPv6 ولا يمنع TOCTOU/DNS rebinding على الاتصال المثبت. `LLM_COMPATIBLE_ENDPOINT` و`EXTERNAL_CONNECTOR_BASE_URL` لا يستخدمان السياسة نفسها؛ الموصل العام لا يطبق timeout أو response-size cap واضحاً.
- **ثغرة تفويض مؤكدة للمراجعة/الإصلاح:** مسار `accounting.controller.ts` لربط الدور يأخذ `:companyId` لكنه لا يمرره إلى `AccountingService.assignRole`؛ الخدمة تستخدم `users:manage` عاماً ولا تتحقق من وجود المستهدف في الشركة. كما أن قائمة الشركات للعملاء قد تكون عامة أو تسريب metadata؛ سياسة visibility غير موثقة.
- **موجود جزئياً:** throttling للمحاولات الفاشلة على login (10/15 دقيقة)، dummy hash، refresh rotation/reuse/logout. لا يوجد rate limit عام لجميع register/refresh/logout/webhooks/LLM، ولا سياسة trust proxy مدروسة. Connect AES-GCM وHMAC/dedupe/tenant scope موجودة لكن الاختبارات محدودة.
- **CI موجود جزئياً:** جودة الخادم وFlutter analyze/tests/Web/Android موجودة. لا dependency audit/SAST/secret scan/SBOM/signing/provenance. Release يقبل localhost API افتراضياً؛ Web tokens ليست HttpOnly وتتطلب HTTPS.
- **القبول:** اختبارات خاصة بكل IP format/rebinding/redirect بلا اتصال داخلي، cross-company CRUD/role، عزل Connect، إعدادات release آمنة، دون lockout أو خدمة خارجية غير معتمدة.

## المرحلة 3 — الموصلات الخارجية

- **موجود ويحتاج إكمال:** Connector عام في migrations 029، status/plan، idempotency/fingerprint/retry. `execute` موجود بالخدمة لكنه غير معروض عبر Controller، ولا يظهر adapter registry/capabilities أو timeout/response-size/tenant scope.
- **موجود جزئياً:** WhatsApp/Meta وassistant/LLM وStore API في `server/src/connect/`; مفاتيح مخزنة AES-GCM، webhook HMAC وevent dedup، feature flags وإعدادات متدرجة. UI في `connect_settings_screen.dart` لكن OAuth معطل، ولا يوجد اختبار server شامل لـwebhook/crypto/LLM/Meta أو rotation.
- **غير موجود:** adapters فعلية لخدمات ERP والدفع والشحن؛ `payment_methods`/`shipping_zones` نصوص معرفة وليست تكاملاً. OAuth أو LLM حي أو Meta لا يُدعى نجاحه.
- **القبول:** محاكاة HTTP mocks فقط، secrets redacted، SSRF policy، capabilities/health/error states واضحة. تفعيل مزود ينتظر provider/account/API contract/secrets/قرار المالك.

## المرحلة 4 — الشركة والمحاسبة والمخزون

- **موجود ومختبر:** ledger مزدوج، العملات التاريخية، مراكز التكلفة، الحسابات الأساسية، مخزون موزون، حجز وصرف ومرتجعات، بنوك وقبض، عروض وعمولات وشراء/استلام/دفعات موردين. الخادم هو مصدر المعاملة.
- **موجود ويحتاج إكمال:** مخطط فترات مالية وإغلاق/منع تعديلات موجود، لكن لا API/UI لإدارة الشركة والفترة؛ دليل الحسابات system-key موجود دون UI كامل لإدارته. بعض عمليات المرتجعات/الشراء لا تغطيها اختبارات widget/end-to-end كفاية. العروض تحفظ funding party دون mapping محاسبي كامل لكل ممول.
- **غير موجود:** UOM/conversion، استيراد Excel وواجهة preview/commit، شاشة شركة وفترة وCOA. إضافة أي منها تحتاج سياسة مالية/قالب معتمد ولا يجوز افتراض ضريبة أو حساب عمولة.
- **القبول:** قيود موزونة وعزل شركة، إدخال/تراجع ذري واختبارات import غير مؤثرة حتى اعتماد القالب.

## المرحلة 5 — السلة والكتالوج وتجربة الشراء

- **موجود ومكتمل جزئياً:** بحث server-side، فلاتر العلامة والسعر والتوفر والترتيب الحتمي، صفحات الكتالوج، تفاصيل المنتج، سلة وCheckout online، قسائم/عروض، idempotency، إعادة تحميل عند 409، وكاش offline وصفي بلا سعر/مخزون. الخدمة تستخدم transaction `BEGIN IMMEDIATE`.
- **موجود ويحتاج إكمال:** لا عرض إجمالي/خصم preview قبل place order؛ اختبارات idempotency متتابعة ولا تثبت التنافس الحقيقي؛ رسائل خطأ عامة. مسار إلغاء طلب legacy يحتاج مراجعة مقابل `inventory_balances`.
- **غير موجود:** wishlist، recommendations، tickets/complaints، back-in-stock notification. لا تُضف جمع بيانات/قنوات إشعار بلا سياسة. Guest checkout موجود بالخادم لكن لا رحلة Flutter مكتملة.
- **القبول:** اختبارات متوازية على آخر وحدة، منع الفاتورة/الخصم/الحركة المكررة، full widget route/device/RTL review. لا يُسمى الشراء offline.

## المرحلة 6 — الشحن والتوصيل

- **موجود جزئياً:** عنوان نصي وحفظه واختياره و`address_snapshot` داخل الطلب؛ order status يسمح `processing→shipped→delivered`.
- **غير موجود:** كيان shipment، tracking timeline، carrier assignment، regions/serviceability، map/geocoding، delivery fee، shipment UI. `shipped` حالة أمر وليست تكاملاً أو إثبات تسليم. Connector generic لا يغيّر ذلك.
- **محجوب بقرار مالك:** carrier/نموذج داخلي، المناطق، الأدوار، رسوم/ضريبة/حساب وممول، consent والموقع/خرائط.
- **القبول قبل تنفيذ أي سياستها:** tenant/order ownership، snapshots ثابتة، انتقالات/audit/idempotency. لا رسوم أو إحداثيات أو provider مُختلقة.

## المرحلة 7 — الطباعة والتقارير والمستخدمون والرسائل

- **موجود:** خدمة PDF/ESC-POS وحقول عربية واختبارات ترويسة/خط، CSV آمن من formula injection، تقارير مالية وعملات ومراكز تكلفة، session rotation/logout، inventory audit، Connect/assistant.
- **موجود ويحتاج إكمال:** لا Flutter UI/Repository لتدفق طباعة الفواتير، PDF tests لا تثبت Arabic shaping أو page breaks أو printer مادي، CSV فقط لا PDF/XLSX تقارير. Connect/WhatsApp يحتاج تكامل وتشغيل/اختبارات أكثر.
- **غير موجود:** branding/logo/document template للشركة، profile/password/email/phone/avatar endpoints، session management UI/revoke all، verification/recovery/email/SMS، biometric/passkeys، activity/audit feed للمستخدم. لا تعد شاشة عنوان الحساب إعداد ملف المستخدم.
- **محجوب بقرار/مزود:** القوالب والشعار والبيانات الضريبية القانونية، email/SMS domains/cost/country، biometrics/passkey، retention/مدة الجلسات، Meta secrets/public webhook.
- **القبول:** فصل ما يمكن فعله محلياً عن الاتصالات الخارجية، tenant authorization، PDF visually inspected، ولا إرسال رسالة حقيقية دون مفاتيح المالك.

## الاستثناءات البيئية المؤكدة عند الجرد

- لا توجد في Sandbox قيم `ANDROID_HOME`/`ANDROID_SDK_ROOT`، ولا `adb`؛ لم يُثبت emulator أو APK محلي. Flutter 3.47.7 وChromium متاحان.
- لا Staging secrets أو حساب مزود خارجي أو قرار صاحب منتج ضمن المدخلات. هذه لا تمنع مراحل المصدر والاختبارات المحلية لكنها تمنع ادعاء تكامل حي أو إطلاق.
- قاعدة التطوير السابقة `.local/alaber-dev.sqlite` موجودة بفحص read-only: integrity=`ok`، 0 foreign-key violations، 32 migration؛ invoice/payment/purchase-order counts صفر. يُمنع استخدامها لتقرير ذمم إنتاجية.

## ترتيب الاعتماديات

1. المرحلة 0 تثبت build/preview وأدوات البيئة دون تغيير منطق المنتج.
2. المرحلة 1 تعتمد على تشغيل المرحلة 0 وتسبق اختبار أي contract محلي؛ لا تغيّر offline من قراءة إلى كتابة دون سياسة.
3. المرحلة 2 تعالج ثغرات egress/company scope وrelease وتسبق adapters الخارجية؛ لا اتصال خارجي مسموح قبلها.
4. المرحلة 3 تكمل adapter contracts آمنة وتعطل غير المعتمد، بعد تثبيت policy الأمن.
5. المرحلة 4 محاسبة/مخزون واستيراد؛ قيم قانونية/مالية تتطلب مالكاً، فلا تنتج قيوداً افتراضية.
6. المرحلة 5 تعتمد على عقود البيع والمخزون بعد اختبارات التزامن وتصحيح الأخطاء المثبتة.
7. المرحلة 6 مستقلة جزئياً، لكنها لا تتضمن رسوم أو carrier/maps قبل قراراتها.
8. المرحلة 7 يمكن تنفيذ PDF/export والجلسات محلياً، بينما recovery والرسائل الخارجية تنتظر مزوداً وسياسة.
9. المرحلة النهائية تجمع كل commits المنشورة، تعيد الاختبارات المتأثرة، وتشغل matrix النهائية على SHA واحد.
