# تقرير baseline وخطة ما قبل التنفيذ — تدقيق أمن المرحلة 2

**التاريخ:** 2026-10-17
**النطاق:** مراجعة read-only مستقلة لنتائج خمس مراجعات موثقة للكود والاختبارات؛ هذا التقرير baseline وخطة قبل التنفيذ فقط.
**نقطة الأساس المنشورة والنظيفة:** `8df1fbaf01af3d1d48c183b66f359f94bacda6b1` على `main`، مع قفل CI للمرحلة 1.
**قيود التنفيذ:** لم تُعدّل ملفات المصدر، ولم تُشغّل خدمات، ولم تُستخدم بيانات أو اتصالات خارجية، ولم يُجرَ اختبار حي لأي مزوّد.

## 1. خط الأساس والنطاق

هذا التقرير يجمع الأدلة المقدمة من خمس مراجعات read-only، ويثبت ما يمكن استنتاجه من الكود والاختبارات فقط. لا يحوّل أي ملاحظة إلى ادعاء عن بيئة الإنتاج، ولا يغيّر دلالات المنتج أو مخطط البيانات. أي قرار يخص سياسة المنتج أو البنية التشغيلية مؤجل إلى مالك محدد قبل التنفيذ.

**سجل المرحلة 1:**

- فحص Quality رقم `39063035436` نجح على SHA الكود `53da249`.
- Flutter Build اليدوي رقم `39063075047` نجح على SHA الكود `53da249`.
- بعد توثيق المرحلة 1، نجح فحص Quality رقم `39063972303` على commit التوثيق النهائي `8df1fba`.
- لا تعني هذه النتائج أن تدقيق المرحلة 2 مكتمل أو أن الإصدار جاهز للإنتاج.

## 2. ملخص المجالات والحالة والخطورة

| المجال | الحالة في baseline | الخطورة/الدور | مصادر الكود والاختبارات |
|---|---|---|---|
| Egress / SSRF | ثغرات/ضوابط غير مكتملة مؤكدة في المسارات المفحوصة؛ أثر الإنتاج غير مثبت | **High** | `server/src/connect/alaber-connect.service.ts:164-177,294-318`; `server/src/connectors/connector.service.ts:31-54`; اختبارات `alaber-connect.test.mjs`, `connector.test.mjs` |
| تفويض المستأجر (Tenant authorization) | فقدان نطاق الشركة في مسارات مؤكدة؛ دلالة global مقابل company تحتاج قراراً | **High** | `accounting.controller.ts:27-29,84-85`; `accounting.service.ts:19-24,52-70,221-240`; migrations `001_identity.ts`, `009_companies_accounts.ts` |
| المصادقة والتقييد (Auth/throttling) | ضوابط تشفير/جلسات جيدة؛ سياسة عنوان المصدر وبعض ضوابط دورة الحياة غير محسومة | **Medium / assurance** | `auth.service.ts:35-56,58-128`; `auth.controller.ts:9-24`; `main.ts:9-35`; اختبارات auth |
| إقلاع HTTP والـ proxy | إعدادات تشغيلية/نشر تعتمد على البيئة، مع defaults ضمنية ومخاطر ضبط | **Medium** | `server/src/main.ts`; auth controller/guard; `alaber-connect.controller.ts` |
| CI / الإصدار / الأسرار | حاجز إصدار مرتفع: defaults غير إنتاجية وتوقيع release بمفتاح debug وفحوصات سلسلة توريد ناقصة | **High — release blocker** | `.github/workflows/flutter-build.yml`; `.github/workflows/quality.yml`; `app/lib/core/networking/api_client.dart`; `app/android/app/build.gradle.kts`; manifests وlockfiles في `server` |

## 3. الحقائق المثبتة مقابل أثر النشر غير المؤكد

### 3.1 Egress / SSRF — High

**حقائق من الكود والاختبارات:**

- `safePing` يفحص DNS ثم يستدعي `fetch` الذي يحل hostname مرة ثانية؛ توجد نافذة TOCTOU/rebinding.
- مصنف `privateIp` غير شامل؛ تقبل المسارات المفحوصة IPv4-mapped IPv6 مثل `::ffff:127.0.0.1` و`::ffff:10.0.0.1` وعدة عناوين special-use في IPv4/IPv6.
- URL الخاص بـ `saveStore` مصدره إدخال المستخدم ويؤدي إلى طلب `HEAD` فعلي.
- `LLM_COMPATIBLE_ENDPOINT` مصدره env فقط، لكنه يرسل Bearer token إلى أي URL مضبوط؛ لا توجد سياسة URL/private/DNS موحدة في هذا المسار. الأثر يعتمد على حماية الإعداد ولم يُثبت وجود compromise.
- `ConnectorService.execute` يتبع redirects افتراضياً ولا يفرض timeout أو body cap في المسار المفحوص. لا يوجد caller منشور حالياً ولا endpoint `execute` مكشوف؛ لا يُعامل كوظيفة حية في الإنتاج.
- تكامل Meta مقيد إلى `graph.facebook.com` ويستخدم `redirect:error` وtimeout جيدين، لكن `response.json` بلا cap لحجم الاستجابة.

**الأثر غير المؤكد:** لا يُستنتج وصول داخلي فعلي أو سرقة token من هذه الأدلة وحدها، ولا يُفترض أن `execute` مكشوف. يلزم مالك لتحديد allowlist أو proxy، وسياسة redirects للمزوّدين، وحدود deadline/bytes.

### 3.2 تفويض المستأجر — High

**حقائق من المسارات المؤكدة:**

- route ‏`/companies/:companyId/users/:targetUserId/roles` يسقط `companyId` عند استدعاء `assignRole`.
- الخدمة تتحقق من global `users:manage` ومن أن الهدف active عالمياً، ثم تكتب إلى global `user_roles`.
- Migration `001` تعرّف `user_roles` بلا `company_id`. لذلك يمكن أن يصل الدور إلى كل الشركات التي ينتمي إليها الهدف.
- `applyCredit` يستخدم global `customers:credit:apply` ويتحقق فقط من أن الشركة active؛ التسجيل يمنح customer عالمياً، وtrigger ينشئ صفوف customer عبر الشركات النشطة. بذلك يستطيع customer بلا membership في B التقدم بطلب ائتمان في B، وفق المسار المؤكد.
- `companies()` يعرض metadata لكل الشركات النشطة لأي دور customer.

**الأثر/الدلالة غير المؤكدة:** لا نغيّر roles إلى company-scoped، ولا نمنع cross-company credit، ولا نعتبر اكتشاف storefront بين الشركات خطأً قبل قرار مالك المنتج/الهوية. الأنماط المجاورة company-scoped وتستحق المقارنة، لكنها ليست بديلاً عن قرار الدلالة.

### 3.3 المصادقة والتقييد — Medium / assurance

**حقائق إيجابية:** salted scrypt، dummy hash، HS256 موقّع مع issuer/audience/expiry، refresh tokens مجزأة/hash، وatomic rotation مع revocation لعائلة reuse كلها ضوابط قائمة.

**حقائق/فجوات:** لم يُعثر على password-change أو recovery أو verification أو MFA. هذا قرار policy لا ثغرة مفترضة. Login throttle هو rolling 10 failures لكل 15 دقيقة ومفتاحه principal **أو** source؛ `request.ip` يسقط إلى literal `unknown` ولا يوجد trusted-proxy صريح. قد ينشئ ذلك shared-bucket DoS أو سياسة IP غير دقيقة تبعاً للنشر. لا يوجد body-size صريح على التطبيق؛ default Fastify البالغ 1 MiB ضمني، كما أن اختبارات HTTP تستخدم bootstrap مختلفاً.

**غير المؤكد:** لا نثق بـ forwarded headers ولا نخترع CIDR للـ proxy. لا نستنتج أن MFA أو recovery مطلوبان قبل قرار مالك السياسة.

### 3.4 إقلاع HTTP والـ proxy — Medium

**حقائق من `server/src/main.ts` والمسارات القريبة:**

- bind wildcard على `0.0.0.0`.
- `rawBody:true` عالمي؛ لا bodyLimit أو request timeout أو security headers أو TLS صريحة في bootstrap المفحوص.
- CORS يستخدم guard دقيقاً `NODE_ENV === 'production'`؛ كل وضع آخر يستخدم fallback محلي، مع `credentials:true` رغم أن tokens هي JSON Bearer وليست cookies.
- لا تستخدم اختبارات HTTP الحالية bootstrap `main` المطابق.
- `.local/dev.env` يشير بـ SQLite إلى checkout آخر؛ mismatch محلي فقط، وليس دليلاً على production.

**الأثر غير المؤكد:** trusted proxy، origins المسموحة، TLS، CSP/HSTS، body policy وtimeouts تتبع النشر/المنتج؛ لا تُملأ بقيم تخمينية في هذه المرحلة.

### 3.5 CI / الإصدار / الأسرار — High release blocker

**حقائق:**

- `flutter-build.yml` يضع Web `API_BASE_URL` افتراضياً إلى `http://localhost:3000/v1`.
- APK لا يستلم `API_BASE_URL` صريحاً، و`app/lib/core/networking/api_client.dart` يسقط إلى localhost.
- `app/android/app/build.gradle.kts` يستخدم debug key لتوقيع release.
- CI يستخدم `npm ci --no-audit` ولا توجد SAST/dependency/secret scan/SBOM ظاهرة في النتائج المقدمة.
- workflows المحلية تعتمد localhost؛ لذلك لا يجوز حظره عالمياً.

**الأثر غير المؤكد:** لا توجد domains canonical لـ staging/prod، ولا signing credential، ولا سياسة scanner/retention أو اختيار package manager. يجب معايرة secret scanning على fixtures الاختبارية وعدم اعتبار localhost في debug/preview عطلاً.

## 4. تغييرات آمنة مسموحة دون قرار مالك

هذه إجراءات دفاعية/اختبارية لا تختار دلالة المنتج أو بيئة النشر:

1. بناء URL/address classifier مركزي وشامل لـ IPv4 وIPv6 وIPv4-mapped وspecial-use، مع fail-closed عند parsing أو DNS غير القابل للتحقق.
2. منع DNS TOCTOU عبر DNS pinning إلى اتصال موثوق، أو الرفض fail-closed إذا تعذر pinning؛ إضافة mocks لاختبارات DNS و`fetch`.
3. فرض `redirect:error` في مسارات egress، وdeadline/timeout وحدود response bytes/body حيث لا تتعارض مع عقد مزوّد موثق؛ اختبارها محلياً دون provider حي.
4. منع تسريب Bearer إلى endpoint غير مصرح به عبر policy موحدة؛ يبقى اختيار allowlist/proxy/provider redirects لقرار المالك.
5. إضافة اختبارات route/service تُثبت تمرير `companyId` وعدم إسقاطه، **من دون** تغيير global/company semantics قبل قرار المالك.
6. فصل أوضاع debug/preview عن production-release؛ جعل release يفشل مغلقاً عند غياب HTTPS وhost/path صريحين ومعتمدين، مع إبقاء localhost مسموحاً فقط حيث يعرّفه الوضع غير الإنتاجي.
7. جعل production APK يتطلب signing secret محمياً وغير debug، وإضافة فحوصات supply-chain (dependency/SAST/secret/SBOM) بعد اختيار المالك للـ scanner والاحتفاظ والمعايرة.
8. إعداد نقاط تحقق صريحة لـ body limit، timeout، proxy، CORS، TLS، CSP/HSTS وMFA/recovery، من دون اختيار قيم تشغيلية أو ادعاء أن policy حُسمت.

## 5. عوائق المالك المطلوبة قبل التنفيذ

1. **مالك الشبكة/المنصة:** هل egress يستخدم allowlist مباشرة أم proxy؟ ما URL allowlist، وسياسة redirects لكل provider، وDNS pinning المقبول؟ وهل يسمح `LLM_COMPATIBLE_ENDPOINT` بمزودات خارجية محددة؟
2. **مالك الهوية/المنتج:** هل `user_roles` global مقصود أم يجب أن يكون company-scoped؟ هل credit وstorefront discovery cross-company مقصودان؟ لا migration أو deny قبل الإجابة.
3. **مالك النشر/المنصة:** ما trusted proxy الموثوق، origins الإنتاج، TLS termination، CSP/HSTS، body limit، request timeout وraw-body policy؟ لا ثقة في forwarded headers بلا هذه السياسة.
4. **مالك الأمن/الهوية:** هل password recovery/change، verification وMFA ضمن policy المرحلة 2 أم خارجها؟ وما سلوك throttle عند `unknown`/proxy؟
5. **مالك الإصدار:** ما canonical staging/prod API hosts وpaths؟ ما signing credential المحمي؟ ما scanner المعتمد، retention، SBOM format، package manager source، وقواعد secret fixtures؟
6. **مالك الجودة/الإطلاق:** ما بوابة قبول production release، ومن يوافق على إلغاء debug signing؟

## 6. خطة تنفيذ Stage 2 غير مدمرة ومرتبة بالاعتماديات

> الخطة التالية تحضيرية/تنفيذية لاحقة؛ لا يوجد تنفيذ مصدر في هذا التقرير.

1. **تثبيت baseline والقرارات (P0):** تثبيت commit `8df1fba...` كسجل مرجعي وربط كل finding بمالك. ابدأ الإجراءات الدفاعية/الاختبارية الواردة في القسم 4 فوراً؛ لا تغيّر schema أو دلالات المنتج أو إعدادات نشر مالكها غير معلوم قبل إجابات blockers ذات الصلة. لا يلزم انتظار كل القرارات لبدء البنود المستقلة الآمنة.
2. **اختبارات الحواجز (P1):** إضافة/توسيع mocks واختبارات contract حول URL parsing، DNS، redirect، deadline، byte caps، auth route context، bootstrap الفعلي، وrelease configuration. يجب أن تفشل الاختبارات على baseline حيث الخلل مثبت، من دون اتصالات خارجية.
3. **طبقة egress موحدة (P2):** تنفيذ classifier وfail-closed/DNS pinning، ثم timeout/response caps وredirect policy. وصل `safePing` و`saveStore` وLLM endpoint وMeta إلى السياسة المناسبة؛ إبقاء `ConnectorService.execute` غير مفترض أنه exposed، لكن تحصينه إن قرر المالك تفعيله.
4. **قرار وتنفيذ authorization (P3):** بعد قرار global/company وcross-company، اختر أقل migration لازمة، حدّث service/controller/queries، وأضف regression tests لـ company mismatch وmembership وmetadata visibility. لا تنفذ migration قبل القرار.
5. **Bootstrap وauth deployment contract (P4):** بعد اعتماد proxy/origins/TLS/body/timeouts، طبّق config validation صريحاً واختبر exact `main` bootstrap. افصل policy lifecycle (MFA/recovery/verification) إلى مسار مستقل إن اعتمدها المالك.
6. **Release hardening (P5):** فصل debug/preview/production، رفض release عند API host/path غير HTTPS ومعتمد، إدخال signing secret المحمي وإزالة debug signing من release، ثم تفعيل scanner/SBOM مع fixtures ومعايرة وretention موثقة.
7. **بوابة التحقق (P6):** تشغيل unit/integration/security tests محلياً/CI فقط، مراجعة diff وmigration، إعادة Quality وFlutter Build، وتوثيق evidence وقرار release. لا live provider test ولا production-readiness claim ضمن هذه المهمة.

## 7. معايير القبول والاختبارات

- **Egress:** اختبارات deterministic ترفض loopback/private/link-local/metadata وIPv4-mapped IPv6 وspecial-use IPv4/IPv6؛ تكشف DNS rebinding بين lookup وconnect؛ تثبت pinning أو الرفض؛ تفشل redirects غير المسموحة؛ تفرض deadline وresponse/body byte caps؛ وتثبت أن Bearer لا يذهب إلى URL غير policy. `saveStore` وMeta وLLM تُختبر عبر mocks فقط.
- **Tenant authorization:** regression tests تمرر `companyId` إلى `assignRole`، وتتحقق من target membership/active وفق قرار المالك؛ تثبت عدم تسرب global role إلى شركة غير مقصودة أو تثبت صراحةً أن global semantics معتمدة؛ تختبر `applyCredit` و`companies()` وفق cross-company policy. أي migration يجب أن يكون قابلاً للمراجعة والتراجع ولا ينفذ قبل القرار.
- **Auth/throttling:** tests للتحقق من scrypt/dummy hash، JWT issuer/audience/expiry، refresh rotation/reuse family revocation، وحدود throttle للـ principal/source و`unknown` وفق trusted-proxy policy؛ لا تعتمد على forwarded headers غير المعتمدة.
- **HTTP bootstrap:** tests تستخدم `server/src/main.ts` الفعلي وتتحقق من body limit، timeout، raw body، CORS origins/credentials، proxy، TLS termination contract وsecurity headers وفق القيم المعتمدة، بدلاً من bootstrap اختبار منفصل.
- **CI/release:** debug/preview يسمحان localhost فقط عند تعريفهما؛ production Web/APK يفشلان مغلقاً دون HTTPS host/path صريح ومعتمد؛ APK release لا يستخدم debug key ويتطلب secret محمياً؛ scans وSBOM تعمل مع lockfile/fixtures دون تسريب الأسرار؛ `npm ci --no-audit` لا يكون بديلاً عن البوابة المعتمدة.
- **Baseline integrity:** تثبت النتائج أن المرجع هو `8df1fbaf01af3d1d48c183b66f359f94bacda6b1`، وأن أدلة Stage 1 المذكورة أعلاه ما زالت قابلة للتتبع؛ أي فشل يُسجل ولا يُخفى بإعادة كتابة التقرير.

## 8. الحدود والبيانات غير المدعاة

- لا توجد درجة أمنية 95/100 أو أي score رقمي مصطنع.
- لا يوجد ادعاء production readiness؛ هذا baseline وخطة pre-implementation فقط.
- لم يُجرَ live provider test، ولم تُستخدم اتصالات خارجية أو بيانات خارجية.
- لا يُفترض أن `ConnectorService.execute` حي أو مكشوف ما لم يثبت caller/endpoint لاحقاً.
- لا تغيير في global/company role semantics، أو cross-company credit/storefront semantics، دون قرار مالك موثق.
- لا تعديل في أي ملف مصدر كجزء من هذه المهمة.
