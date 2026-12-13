# سجل فجوات الإغلاق وخطة القبول — 2026-10-24

هذا هو السجل الفني النشط للمصدر الرئيسي. “منفذ محلياً” يعني وجود تغيير واختبار ناجح في مساحة العمل فقط، ولا يعني قبول CI أو جاهزية الإنتاج.

## استمرار Offline First — المرحلة A (2026-10-25)

بدأت طبقة القراءة والكتابة المشتركة typed في `app/lib/core/local_offline/`، وأضيفت `readLocalFirst` و`queueMutation` إلى `OfflineRepositorySupport` مع اختبارات source/freshness وscope/idempotency. دُمج عقد القراءة في الفرع Offline من `CatalogRepository.products`، مع اختبار مقصود بأن تدفق API Online يبقى عاملاً عند وجود إسقاط محلي. هذا امتداد لخطة Offline First، وليس إغلاقاً للمرحلة: لم تُشغّل بوابات Flutter لغياب SDK على مضيف `aarch64`، فلا تُعد الاختبارات ناجحة قبل تشغيلها. التفاصيل والحدود الأمنية في `docs/OFFLINE-FIRST-PHASE-A-CONTINUATION-2026-10-25-AR.md`. تبقى migrations والشاشات خارج النطاق حتى إغلاق A، وتبقى العضوية والأدوار وصلاحيات الشركة وإعداداتها التشغيلية online-authoritative وبلا outbox.

## استمرار التنفيذ 2026-10-25 — قراءة أعضاء الشركة السحابية

| الحالة | SHA/الفرع | الدليل والنطاق |
|---|---|---|
| منجز ومدفوع — مرحلة القراءة فقط | `64c1554252122196b90cee77577815303b2fc64b` على `main`؛ السلف `4408b50` | أضيف `GET /companies/:companyId/users` مع تحقق `companies:manage` على الشركة المحددة، ويعيد الأعضاء النشطين فقط مع `id` والبريد والاسم والحالة وتاريخ العضوية وأدوار/صلاحيات فريدة مرتبة. اختبار API يثبت النطاق، حجب الشركة غير المصرح بها، غياب صلاحية الدور الممنوح لشركة أخرى، واستبعاد العضو الموقوف. |
| منجز ومدفوع — واجهة موحدة للقراءة | `64c1554252122196b90cee77577815303b2fc64b` | رُبطت الجلسة السحابية بمصدر API الفعلي دون مستخدم بديل، وبقيت الجلسة المحلية على `LocalUserAdminRepository`. تتطلب الشاشة `screen:permissions` و`companies:manage`؛ لا اختيار افتراضي عند تعدد الشركات، ولا أدوات كتابة سحابية/offline في هذه الدفعة. أُخفي مدخل الإدارة عن غير المخولين مع اختبارات policy. |
| بوابات هذه الدفعة ناجحة محلياً على SHA المدفوع | `64c1554252122196b90cee77577815303b2fc64b` | Linux x64، Flutter 3.47.7 / Dart 3.13.5: `flutter analyze --no-fatal-infos` ناجح، `flutter test` ‏172/172، و`flutter build web --release` أنشأ `app/build/web`. الخادم: `npm run lint` ناجح، `npm run build` ناجح، و`npm test` ‏186/186. `git diff --check` نظيف قبل commit، و`main` المحلي يطابق `origin/main`. هذا دليل تشغيل محلي، وليس ادعاء قبول CI أو نشر Web/APK. |
| التنفيذ مدفوع إلى `main`؛ الإصلاح البنيوي يتبعه | الأساس `979259d7cb8094802932ebd8ba33720055789564`؛ التنفيذ `5238612ad486f3344cabfc95b4337edf56a7c2f9`؛ فصل شاشة الإدارة `640973cb6728ecda485baeb339f16a3baa3b0d93` | أضيفت خدمة خادم مستقلة وعقود منح البريد/إلغاء العضوية/إسناد الدور وإزالته؛ تتطلب كل كتابة `companies:manage` و`users:manage` معاً داخل الشركة. allow-list: `customer`, `catalog_manager`, `order_manager`, `accountant`, `inventory_manager`, `credit_manager`؛ `admin` ممنوع. حماية آخر مدير تحسب الأعضاء النشطين ذوي الصلاحيتين الفعليتين. التدقيق الذري وعمليات Flutter السحابية online-authoritative بلا SQLite/outbox، مع إبقاء التطبيق موحداً. فحوص الخادم وQuality المحلية ناجحة، لكن تحليل/اختبار Flutter وCI الرسمي ما زالا غير مؤكدين؛ لا تُعد المرحلة مغلقة حتى ينجحا. |
| متبقي بعد وحدة الصلاحيات | مفتوح | إغلاق عقد المزامنة (ملكية/tenant typed لكل كيان، unsupported outbox، الاسترداد وlease/backoff/dead-letter، idempotency والتعارضات واختبار عميلين على staging)، ثم قبول البنوك/المحافظ/المدفوعات/الإشعارات end-to-end، ثم UX الشبكة والوصول وRTL/LTR والاستجابة وقارئ الشاشة، وأخيراً بوابة الإنتاج (CI/staging/TLS/DAST/KMS/backup-restore/signing/monitoring/rollback وموافقات أصحاب الاختصاص). التطبيق يبقى تطبيق Flutter واحداً؛ لا إنشاء لتطبيق عميل مستقل. |

## استمرار التنفيذ 2026-10-25 — كتابة عضوية الشركة وأدوارها السحابية

**الحالة: التغييرات دُفعت إلى `main`؛ مرحلة الإغلاق ما زالت غير مكتملة.** جرى الاستنساخ على `main` بعد التحقق من أن `origin/main` يطابق SHA الأساس `979259d7cb8094802932ebd8ba33720055789564` وأن نسخة الاستنساخ نظيفة. لم تتوفر في هذه البيئة نسخة عمل سابقة غير ملتزمة؛ لذلك لا يُدّعى حفظ محاولة محلية لم تكن في المستودع البعيد. commit التنفيذ الوظيفي هو `5238612ad486f3344cabfc95b4337edf56a7c2f9`، وتبعه refactor لفصل منطق mutations إلى `app/lib/features/account/permissions_cloud_mutations.dart` في commit `640973cb6728ecda485baeb339f16a3baa3b0d93`. الدفع إلى `main` لا يعني اجتياز بوابات Flutter أو قبول CI أو جاهزية الإنتاج.

**الخادم:** أضيفت `CompanyUsersAdminService` في `server/src/accounting/company-users-admin.service.ts` وسُجلت عبر `AccountingModule`. العقود هي `POST /companies/:companyId/memberships` بجسم `{email}`، و`POST /companies/:companyId/access/:targetUserId/revoke`، و`POST /companies/:companyId/users/:targetUserId/roles` بجسم `{roleCode}`، و`DELETE /companies/:companyId/users/:targetUserId/roles/:roleCode`. المسار القديم لمنح العضوية يمر أيضاً عبر الخدمة الجديدة، وبقي `GET /companies/:companyId/users` محمياً بـ`companies:manage`.

التحقق النهائي للكتابة يتطلب `companies:manage` و`users:manage` ضمن الشركة المحددة معاً. منح البريد لا ينشئ حساباً؛ يقبل حساباً موجوداً ونشطاً فقط ويضيف العضوية ودور `customer` في transaction واحدة. النتيجة مميزة عند التكرار ولا تتضاعف الصفوف. لا تُخزن أي mutation في SQLite المحلية أو Atomic Outbox أو طابور مزامنة، ولا تُحدّث الواجهة القائمة تفاؤلياً. إلغاء العضوية يدوّن الأدوار المحذوفة ويتحقق من cascade إلى `user_company_roles`. حماية آخر مدير تستخدم الاجتماع الفعلي للصلاحيتين على كل عضوية نشطة، داخل `BEGIN IMMEDIATE`، ولا تعتبر المستخدم الموقوف بديلاً. أحداث النجاح ضمن transaction؛ أحداث الرفض بعد rollback، وتشمل actor والشركة والهدف أو الكيان والنتيجة و`roleCode` حين ينطبق، من دون تخزين البريد في metadata.

**Flutter:** بقي المنتج تطبيق Flutter واحداً شاملاً، بلا تطبيق عميل مستقل أو تجربة إدارة منفصلة. جلسة السحابة تستخدم `CompanyAdminRepository.cloudUsers` ومكالمات Dio مباشرة، والجلسة المحلية تبقى على `LocalUserAdminRepository`. أدوات الكتابة لا تظهر إلا عند توافر `screen:permissions` و`companies:manage` و`users:manage` للشركة المختارة نفسها. أضيفت حوارات المنح والتأكيد، أسماء أدوار عربية/إنجليزية، حذف الأدوار من allow-list فقط، رسائل أخطاء Dio مترجمة، وإعادة جلب القائمة من الخادم بعد النجاح. لم يضف تعديل صلاحيات فردية سحابية.

**نتائج البوابات الفعلية:** محلياً نجحت `npm ci --no-audit --no-fund` و`npm audit --audit-level=high --no-fund` و`npm run lint` و`npm run build` و`npm test` من `server/`؛ اختبارات الخادم `191 passed, 0 failed`. نجحت أيضاً اختبارات release `7/7` واختبارات artifact `5/5`، وفحص `dist` الذي مسح 476 مدخلاً بلا payload محظور، واختبار `scripts/test-dev-process.sh`، و`git diff --check`. فحص `python3 scripts/check-line-limits.py` كشف في أول دفعة أن `permissions_screen.dart` بلغ 586 سطراً؛ فُصلت mutations إلى mixin بملف مستقل، وصار الملفان 419 و207 أسطر، واجتاز الفحص بعد الإصلاح مع 10 تحذيرات لملفات أخرى بقيت دون الحد.

على SHA المنشور النهائي `de0013192c37b3ecbb24fa238044894c9c45c8e9`، أظهر [Quality run 40150814585](https://github.com/AlABER2026/AlABER19.10.2026-p-2026-10-24/actions/runs/40150814585) و[Flutter Build run 40150814556](https://github.com/AlABER2026/AlABER19.10.2026-p-2026-10-24/actions/runs/40150814556) النتيجة `failure` خلال نحو ثانيتين قبل أي خطوة؛ الوظائف سجلت `steps: []` و`runner_name` فارغاً، ولم يتوفر log للخطوات. كما أعاد طلب annotations خطأ `403` لأن صلاحية الرمز لا تشمل قراءة checks. لذلك لا تُفسر هذه النتيجة على أنها فشل اختبار مصدر أو نجاحه؛ يلزم تشغيل CI مجدداً على runner متاح والحصول على سجلاته. محلياً، أوامر Flutter الثلاثة توقفت برسالة `flutter: command not found` (`exit 127`) على مضيف `aarch64`، فلا يوجد حتى الآن تحليل أو اختبار Flutter أو بناء Web/APK. لم يُجرَ staging أو إنتاج. وجّه المستخدم بالدفع رغم بقاء هذه البوابات مفتوحة؛ لا يُدّعى اجتيازها.

### فحوص لازمة عند توفر Flutter SDK

في بيئة Flutter 3.47.7 الرسمية التي يعتمدها workflow (مع تسجيل `flutter --version` و`dart --version`)، شغّل من `app/`: `flutter pub get`، ثم `flutter analyze --no-fatal-infos`، و`flutter test --coverage` للمجموعة كلها، و`flutter build web --release`. راجع خصوصاً `test/features/company_admin_repository_test.dart` و`test/features/account/permissions_cloud_admin_test.dart` و`test/features/account/permissions_screen_test.dart` و`test/features/local_user_admin_repository_test.dart`، واحفظ العدد والنتائج. شغّل كذلك `python3 scripts/check-line-limits.py` من الجذر.

في Quality CI، تحقق من نجاح `npm ci --no-audit --no-fund`، و`npm audit --audit-level=high --no-fund`، و`npm run lint`، و`npm test`، ثم من `server/` شغّل `node --test ../scripts/test-production-release.mjs` و`node --test ../scripts/test-production-artifacts.mjs` و`node ../scripts/check-production-artifacts.mjs --server-dist dist` و`bash ../scripts/test-dev-process.sh`. هذه البوابات نجحت محلياً الآن، لكن يلزم CI أخضر بعد الإصلاح. في Flutter Build CI، يجب أن تمر `flutter analyze --no-fatal-infos` و`flutter test --coverage` و`flutter build web --release` ثم `node ../scripts/check-production-artifacts.mjs --web-dir build/web`. إذا كان APK ضمن تسليم الإصدار، شغّل `flutter build apk --release --split-per-abi` وفحص Web/APK معاً كما في `.github/workflows/flutter-build.yml`. راجع تغطية العضوية والأدوار وحالات 401/403/404/409/400/5xx والشبكة؛ لا يُسجل نجاح أي بوابة قبل نتيجة فعلية.

**المتبقي قبل إغلاق المرحلة:** تنفيذ قائمة Flutter أعلاه وتسجيل نتائجها، ثم مراجعة CI الرسمية وAPK/artifact scan والتغطية إن لم تُجر. تظل البنود الأوسع مفتوحة: إغلاق عقد المزامنة لبقية الكيانات، قبول البنوك والمحافظ والمدفوعات والإشعارات end-to-end، فحص UX الشبكة والوصول وRTL/LTR، وبوابات الإنتاج من staging وTLS وDAST وKMS والنسخ الاحتياطي والاستعادة والتوقيع والمراقبة والـrollback.

## ما أُنجز في دفعة التوحيد

| الحالة | الأولوية | البند | دليل الحالة/معيار الإغلاق |
|---|---:|---|---|
| منفذ محلياً | P0 | تطبيق واحد | مسار Flutter واحد ومعرّف Android `com.alaber.app`؛ workflow ينتج Web/APK موحدين. اختبارات release scripts: 12/12 |
| منفذ محلياً | P0 | حماية الإدارة | إدارة المستخدمين تتطلب صلاحية الشركة ضمن نطاق محدد أو owner محلي؛ رابط الحساب القديم يمر إلى المسار المحمي. شُغّلت اختبارات policy وFlutter على SHA `64c1554` كما في سجل الاستمرار أعلاه |
| منفذ محلياً | P0 | حفظ الأسعار المحلية | إزالة التنظيف التلقائي لأسعار cache/entity records عند فتح SQLite؛ اختبار regression يحفظ أسعار المنتجات والمتغيرات |
| منفذ محلياً | P0 | أمان migrations | سجل migrations يجب أن يكون بادئة متصلة وبالترتيب؛ فجوة سجل قديم توقف الإقلاع قبل إعادة تطبيق SQL هدّام، والاختبار يثبت حفظ الأسعار |
| منفذ محلياً | P1 | النسخ الاحتياطي | الأمر الافتراضي يمر بمسار retention؛ plaintext المحلي يحتاج `NODE_ENV=development/test` وخياراً صريحاً؛ خارج هذين الوضعين يلزم مفتاح تشفير. اختبارات الإنتاج ضمن مجموعة الخادم |
| ناجح محلياً | P1 | بوابات الخادم والإصدار | في الأساس السابق `npm audit` أظهر صفر ثغرات وrelease/artifact tests 12/12 وserver scan مرّ على 467 مدخلاً وprocess ownership tests ناجحة؛ في استمرار 2026-10-25 أعيد `npm run lint` و`npm run build` و`npm test` ‏186/186. لم يُعَد تشغيل npm audit أو scan في هذه الدفعة لعدم تغيير التبعيات أو إعدادات النشر |

## بوابات البناء

ملاحظة ARM64 في سجل الدفعة السابقة تاريخية ولا تصف استمرار 2026-10-25: وُفرت بيئة Linux x64 فعلية وجُلب Flutter الرسمي 3.47.7 (Dart 3.13.5)، فشُغّلت بوابات التحليل والاختبار وبُني Web release بنجاح على SHA `64c1554252122196b90cee77577815303b2fc64b`. لم يُبن APK أو يُشغّل emulator في هذه الدفعة؛ ولا تزال بوابات artifact/CI والإنتاج الواردة أدناه مفتوحة.[1][2][3]

| الحالة | الأولوية | البند | دليل الإغلاق |
|---|---:|---|---|
| قيد التحقق | P0 | تشغيل Flutter gates على SHA مرشح | على SHA `64c1554` نجح analyze و172 اختباراً وبناء Web release على runner x64؛ ما زالت تغطية الاختبارات، APK/artifact scan، ونتيجة CI الرسمية مطلوبة قبل إغلاق البوابة بالكامل |
| مفتوح | P0 | دمج المصدر الموحد | مراجعة التغييرات وCI أخضر، ثم دمج الفروع المقصودة فقط في الفرع الرئيسي |
| مفتوح | P0 | خط أساس نظيف | مستودع خاص مستقل وفرع `main` واحد، ومخرجات بناء موحدة، دون أسرار أو artefacts محلية |
| مفتوح | P1 | اكتمال offline-first | مصفوفة قراءة/كتابة للكتالوج والأسعار والسلة والطلبات والمخزون والشراء والمحاسبة/الضرائب والبنوك/المحافظ والإشعارات والصلاحيات؛ SQLite typed، restart/outbox/retry/conflict، وحدود العمليات التي يجب تأجيلها حتى الاتصال |
| مفتوح | P1 | وضع الخادم الرئيسي المحلي | API/SQLite الحالية تعمل كخدمة NestJS منفصلة؛ يلزم تصميم وتشغيل server-mode محلي مع health/backup/security وربط التطبيق به. لا يُدعى أن الخادم مضمّن في APK |
| مفتوح | P1 | عقد المزامنة | عقد typed وownership/tenant لكل كيان، تعارضات update/delete، idempotency/crash windows/lease/backoff/dead-letter، واختبار عميلين مستقلين على staging؛ الأجهزة الطرفية مؤجلة حتى ذلك الوقت |
| مفتوح | P1 | المحاسبة والضرائب والتسويات | توازن القيد والفاتورة والصافي والإجمالي والضريبة والمرتجعات والدفعات الجزئية والتقريب والعملات؛ اعتماد jurisdiction من المالك المختص |
| قيد التحقق | P1 | المحافظ والبنوك والمدفوعات | الكود وAPI موجودان؛ يلزم قبول end-to-end للصلاحيات والإثبات والتحويل والاسترداد والتسوية وعقد offline/sync |
| قيد التحقق | P1 | الإشعارات | backend/outbox موجود؛ يلزم قبول inbox Flutter والحالات والصلاحيات والترجمة وربط الدفع/القيود مع المزامنة |
| مفتوح | P2 | تجربة الشبكة والوصول | stale/pending/failed/conflict، حل التعارض، العربية/الإنجليزية وRTL/LTR، الشاشات الصغيرة وقارئ الشاشة |
| مفتوح | P0/P1 | بوابة الإنتاج | staging، TLS/DAST، أسرار/KMS وتدوير، backup/restore drill وRPO/RTO، توقيع Android، monitoring، crash/ANR، canary/rollback وموافقات QA/DB/Security/Accounting/Flutter |

## قواعد القبول

“Baseline ready” يعني تطبيقاً موحداً وفحوص خضراء على SHA واحد وسجلاً تقنياً واضحاً؛ ولا يساوي “offline-complete” أو “production ready”. يؤجل اختبار تعدد الأجهزة حتى إغلاق offline-first وتشغيل الخادم الرئيسي واختبار المزامنة. لا يُعلن الإنتاج قبل الأدلة الفعلية وموافقات أصحاب الاختصاص.

## المراجع

[1]: https://storage.googleapis.com/flutter_infra_release/releases/releases_linux.json "Flutter official Linux release metadata"
[2]: https://docs.flutter.dev/release/release-notes/release-notes-3.47.0 "Flutter 3.47.0 official release notes"
[3]: https://developer.android.com/studio/run/emulator-acceleration "Android Emulator acceleration requirements"
