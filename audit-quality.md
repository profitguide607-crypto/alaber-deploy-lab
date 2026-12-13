# تقرير تدقيق الجودة: الاختبارات وCI/CD

**النطاق:** الاختبارات، التحليل الثابت، التغطية، خطوط CI، البناء والتعبئة، قابلية إعادة الإنتاج، والفشل المخفي فقط.

**المستودع/النقطة المفحوصة:** `/home/ubuntu/audit-project`، commit `4382642b65961fb48d1639022cc9a01b2047f46f` (`main`).

**القرار:** **FAIL** — توجد اختبارات خادم حمراء مثبتة في بيئة التدقيق، كما أن اختبارات Flutter لا يمكن تنفيذها محلياً بسبب غياب Flutter، ولا توجد بوابة PR لتطبيق Flutter.

**الدرجة:** **3.5/10**

> لم أعدّل كود الإنتاج. أوامر التحقق أنشأت/حدّثت فقط مخرجات تجاهلها Git مثل `server/dist` و`server/node_modules`.

## 1. ملخص تنفيذي

| المحور | الحالة | الحكم |
|---|---|---|
| TypeScript lint/build | مثبت النجاح | `npm run lint` = 0، ومرحلة build داخل `npm test` بدأت بنجاح قبل الاختبارات |
| اختبارات الخادم | **فشل مثبت** | `npm test` = exit 1؛ 102 اختباراً، 93 ناجحاً، 9 فاشلة |
| اختبارات حارس الإصدار | ناجحة | 6/6، exit 0 |
| فحوص ملكية العمليات | ناجحة | exit 0 |
| npm dependency audit | ناجح في هذه اللقطة | `found 0 vulnerabilities` عند مستوى high |
| Flutter analyze/test/coverage | غير قابل للتحقق محلياً | أمر `flutter` غير موجود؛ لم أدّع نجاحه |
| CI على PR لتطبيق Flutter | فجوة مؤكدة | workflow Flutter لا يحتوي `pull_request` |
| التغطية | غير كافية كـ release gate | Flutter يولّد coverage فقط بلا threshold أو upload؛ الخادم بلا coverage command |
| إعادة الإنتاج | جزئية | lockfiles و`npm ci` موجودان/ناجحان، لكن action refs غير مثبتة بالـ SHA وهناك ازدواج package-manager محتمل |

## 2. الأدلة التشغيلية الفعلية

### 2.1 ما نجح

- `cd server && npm run lint` → **exit 0** (`tsc --noEmit -p tsconfig.json`). الأمر نفسه معرف في `server/package.json:15`.
- `cd server && npm ci --ignore-scripts --no-audit --no-fund` → **exit 0**، وتمت إضافة 105 حزم بنجاح في بيئة التدقيق.
- `cd server && npm audit --audit-level=high --no-fund` → **exit 0**، والنتيجة: `found 0 vulnerabilities`.
- `node --test scripts/test-production-release.mjs` → **6/6 pass، exit 0**. يغطي ذلك URL production، secrets/signing، workflow، وGradle assertions، وليس بناء artifact فعلياً.
- `bash scripts/test-dev-process.sh` → **exit 0**: فحوص PID ownership وfail-closed port وpidfd shutdown نجحت.
- `python3 scripts/check-line-limits.py` → **exit 0**، لكنه أصدر 5 تحذيرات تحت حد 500 سطر.

### 2.2 فشل الاختبارات المثبت

الأمر:

```text
cd /home/ubuntu/audit-project/server && npm test
```

النتيجة المتكررة:

```text
exit=1
# tests 102
# pass 93
# fail 9
# cancelled 0
# skipped 0
```

الفشل ليس بسبب توازي الاختبارات فقط؛ تكرار الأمر مع `--test-concurrency=1` أعطى نفس النتيجة: **102/93/9**.

الفشل الصريح في cardinality هو `35 !== 34`، ومن أمثلته:

- `server/test/database.test.mjs:19` يتوقع 34 migration؛ و`:53` يتوقع قائمة تنتهي بـ `034_manual_shipments`.
- `server/test/backup.test.mjs:24` يتوقع 34.
- `server/test/backup-retain.test.mjs:61` يتوقع 34.
- `server/test/restore.test.mjs:67,98,133` تتوقع 34.
- المصدر الفعلي يسجل migration جديدة: `server/src/database.service.ts:41` يستورد `035_sync_transport`، و`:78` يضيف `{ id: '035_sync_transport', ... }`.
- الاختبار الفعلي أظهر `actual: 35` و`expected: 34`، كما ظهر في `server/test/database.test.mjs:19` و`server/test/restore.test.mjs:67`.

قائمة الاختبارات الفاشلة في التشغيل الكامل:

```text
not ok 3   - test/api.test.mjs
not ok 11  - test/company-scoped-api.test.mjs
not ok 21  - encrypted retention backup leaves only a private, decryptable artifact and prunes expired copies
not ok 23  - backs up SQLite and verifies the restored database
not ok 66  - applies all migrations and safely reruns them
not ok 68  - records migration checksums and uses one central schema
not ok 98  - restores a verified plaintext backup atomically to a new private database file
not ok 99  - decrypts an encrypted backup, validates it, and restores without exposing the key
not ok 100 - requires explicit opt-in for pre-existing unauthenticated AES-CBC backups
```

الاختبارات 66 و68 و98 و99 و100 موثقة السبب الجذري المباشر (توقع 34 مقابل 35). أما فشل `api.test.mjs` و`company-scoped-api.test.mjs` و`backup-retain` فتم إثباته كفشل test process، لكن لم يُعزل له سبب مستقل بأمان ضمن هذا المحور؛ لذلك يصنف سببه التفصيلي **غير متحقق**، ولا يجوز اعتباره نجاحاً أو ضوضاء عابرة.

## 3. الفجوات المصنفة

### P0 — مانع إطلاق: بوابة الخادم حمراء

**الحالة: مثبتة.** `server/package.json:16` يعرّف `npm test` كـ `tsc -p tsconfig.build.json && node --test test/*.test.mjs`، و`.github/workflows/quality.yml:35-36` يشغله في CI. التشغيل الفعلي يفشل بـ 9/102 اختباراً. الفشل يطال migration/backup/restore، وهي مسارات تشغيل حساسة؛ لا يمكن إصدار release مع test gate أحمر.

**الإغلاق المطلوب:** تحديث/إصلاح عقود اختبارات migration بعد مراجعة migration `035_sync_transport`، ثم عزل وتحليل فشلي API/retention، وتشغيل الاختبارات من بيئة نظيفة مرتين على الأقل مع `npm ci`، وإثبات `npm test` = 0.

### P1 — عالٍ: تغييرات Flutter في PR لا تمر عبر CI

**الحالة: مثبتة من workflow.** `.github/workflows/flutter-build.yml:3-24` يحتوي `workflow_dispatch` و`push` فقط (`main`, `develop` مع paths)، ولا يحتوي `pull_request`. في المقابل، `.github/workflows/quality.yml:3-5` يملك `pull_request` لكنه لا يشغل Flutter؛ job الخادم يبدأ عند `quality.yml:15` ويعمل داخل `server`.

**الأثر:** يمكن دمج تغيير في `app/**` دون `flutter analyze` أو `flutter test` أو بناء Web/APK على حدث PR، ما يخفي كسر التطبيق حتى push لاحق أو تشغيل يدوي.

**الإغلاق المطلوب:** إضافة PR workflow/job لتطبيق Flutter (مع paths مناسبة)، وجعل branch protection يتطلب نتيجته، ثم إثبات PR تجريبي يغير Dart ويفشل عند كسر test/analyze.

### P1 — عالٍ: التغطية ليست بوابة ولا توجد نتيجة قابلة للمراجعة

**الحالة: مثبتة جزئياً من الملفات، والتنفيذ المحلي غير قابل للتحقق.** `flutter-build.yml:53-54` و`:141-144` يشغلان `flutter test --coverage`، لكن لا يوجد threshold، ولا upload لـ `coverage/lcov.info`، ولا تقرير/تعليق PR، ولا artifact coverage. كما أن `.gitignore:16` و`app/.gitignore:34-35` يتجاهلان coverage. في الخادم، `server/package.json:16` يشغل tests بلا `c8`/`nyc`/بديل أو حد تغطية.

**الأثر:** كلمة `--coverage` لا تمنع انخفاض التغطية ولا توفر trend أو evidence محفوظاً. لم أحتسب نسبة تغطية مخترعة؛ لا توجد نتيجة موثقة في هذه اللقطة.

**الإغلاق المطلوب:** اختيار أداة coverage لكل مكوّن، نشر التقرير كـ artifact/PR summary، تحديد baseline وحد أدنى تدريجي، وجعل الانخفاض/الفشل واضحاً ومُلزماً بعد معايرة أولية.

### P1 — عالٍ/مشروط: artifact production اختياري ولا توجد provenance

**الحالة: مثبتة في workflow، والأثر التشغيلي مشروط بسياسة الإصدار.** job production موجود في `.github/workflows/flutter-build.yml:98-103` ويجري validation/signing/build في `:115-163`. لكن رفع artifacts مشروط بـ `inputs.upload_artifacts` في `:164-190`، ومدخل dispatch الافتراضي `false` في `:15-19`. لا توجد في الملفات فحوص checksum أو SBOM أو attestations/provenance.

**الأثر:** يمكن تنفيذ build production بنجاح دون الاحتفاظ بـ Web/APK artifact داخل run، ما يصعّب إعادة الإثبات أو التسليم. إذا كانت سياسة خارجية تحفظ artifact، فهذا الأثر **محتمل** وليس مثبتاً من المستودع.

**الإغلاق المطلوب:** جعل artifact المطلوب للإصدار إلزامياً في job release، تفعيل `if-no-files-found: error` لكل target، توليد SHA-256 وSBOM/attestation، وتوثيق retention واسم الإصدار والـ commit.

### P1 — عالٍ: فحوص سلسلة التوريد محدودة

**الحالة: مثبتة.** `.github/workflows/quality.yml:29-32` يشغل `npm ci` ثم `npm audit --audit-level=high` فقط. لا توجد ملفات/أوامر ظاهرة لـ SAST أو secret scanning أو SBOM أو dependency review؛ البحث الفعلي في `.github`, `scripts`, manifests لم يجد configuration مماثلة.

**الإيجابي:** `npm audit` الحالي نجح بـ 0 vulnerabilities، لكن ذلك لا يعادل SAST/secret/SBOM ولا يضمن تغطية Flutter dependencies.

**الإغلاق المطلوب:** اعتماد scanners موثقة ومثبتة الإصدارات، معايرة fixtures الاختبارية، منع التسريب في logs، ونشر SBOM مرتبطة بالـ commit/artifact.

### P2 — متوسط: قابلية إعادة الإنتاج غير مكتملة بسبب action refs عائمة وازدواج lockfile

**الحالة: مثبتة كفجوة، مع نجاح جزئي.** توجد `server/package-lock.json` و`app/pubspec.lock`، و`npm ci` نجح. Node وFlutter مثبتان في workflow (`quality.yml:26` = `22.13.0`، و`flutter-build.yml:44`/`:134` = `3.47.7`). لكن actions تستخدم tags عائمة (`actions/checkout@v4`, `actions/setup-node@v4`, `subosito/flutter-action@v2`)، ولا يوجد `.nvmrc`/`.node-version`. كما يوجد `server/pnpm-lock.yaml` بجانب `server/package-lock.json` بينما CI يختار npm، من دون سياسة موثقة تمنع drift بين managerين.

**الإغلاق المطلوب:** pin actions إلى commit SHA مع تحديث آلي مضبوط، توثيق Node/Flutter toolchain، اختيار npm أو pnpm كمسار وحيد (أو إثبات تطابقهما)، وإضافة تحقق lockfile/clean-room دوري.

### P2 — متوسط/محتمل: اختبارات واجهات/أجهزة وiOS غير ممثلة في هذه البوابة

**الحالة: غير قابل للتحقق محلياً ومثبت من حدود workflow فقط.** يوجد 23 ملف اختبار Flutter مقابل 91 ملف مصدر (`find app/test` و`find app/lib`)، لكن لا يمكن تشغيل Flutter في sandbox: `command -v flutter` أعاد exit 1 و`flutter_checks_exit=127`. workflow يختبر Web وAndroid build فقط (`flutter-build.yml:55-68`) ولا يظهر job لـ iOS/device/accessibility/network throttling.

**التصنيف:** عدم وجود هذه الاختبارات في الملفات قابل للملاحظة، لكن ملاءمة ذلك لمتطلبات المنتج غير قابلة للتحقق؛ لا أعتبرها دليلاً على أن كل المسارات غير مغطاة.

**الإغلاق المطلوب:** توفير runner macOS/Android عند الحاجة، إضافة smoke/integration tests ذات قيمة، وتوثيق ما هو خارج نطاق CI ولماذا.

### P3 — منخفض: تحذيرات حد حجم الملفات

**الحالة: مثبتة وغير مانعة حالياً.** `scripts/check-line-limits.py` نجح، مع تحذيرات:

- `app/lib/core/localization/app_strings.dart` = 412 سطراً.
- `app/lib/features/connect/connect_settings_screen.dart` = 476.
- `server/src/accounting/accounting.service.ts` = 407.
- `server/src/commerce/commerce.service.ts` = 443.
- `server/test/api.test.mjs` = 463.

الحد الحاجز 500 سطر، لذلك هذا ليس سبب FAIL الحالي.

## 4. الفشل المخفي ومخاطر false green

1. **فشل test suite لا يمكن تخفيفه إلى تحذير:** `npm test` يخرج 1، لكن أي مسار release لا ينبغي أن يتجاوز job `quality/server`.
2. **تغطية Flutter يمكن أن تصبح false green من منظور التغطية:** الأمر يولد coverage فقط؛ بلا threshold/upload لا يوجد gate أو دليل قابل للمقارنة.
3. **تطبيق Flutter خارج PR gate:** غياب `pull_request` في workflow يسمح بدمج app change بلا analyze/test/build.
4. **فشلا API/company-scoped غير معزولين:** Node test runner يعرض أحياناً `failureType: ERR_TEST_FAILURE` و`error: test failed` دون root assertion في الملخص؛ يلزم تشغيل كل ملف منفرداً مع log كامل قبل قبول الإصلاح.
5. **نطاق test glob:** `server/package.json:16` يشغل `test/*.test.mjs` فقط. الملف `server/test/commerce-checkout-worker.mjs` لا يطابق النمط؛ قد يكون helper مقصوداً، لكن يجب إثبات أنه ليس test executable أو إضافته صراحة.
6. **عدم وجود provenance:** نجاح build، حتى لو تحقق في GitHub، لا يثبت artifact قابل الإسناد إلى commit ما لم يُرفع ويُختم checksum/attestation.

## 5. فحوص لم يمكن تنفيذها بأمان/توفرها

- لم يكن Flutter SDK موجوداً (`command -v flutter` فشل)، لذلك لم أشغّل `flutter analyze` أو `flutter test --coverage` ولم أدّع نجاحهما.
- لم أشغّل build Android/Web محلياً؛ الاعتماديات/SDK غير متاحة محلياً، وأي ادعاء نجاح يجب أن يأتي من run CI محفوظ لا من workflow YAML.
- لا يوجد في هذه اللقطة تقرير coverage محفوظ أو run ID يمكن استخدامه لإثبات coverage/CI history.
- لم أعدّل production code أو اختبارات الإصدار لإخفاء الفشل.

## 6. خطة إغلاق تنفيذية مرتبة

1. **P0 — إصلاح الأحمر أولاً:** راجع migration `035_sync_transport` وعقود cardinality/checksum. حدّث assertions فقط إذا كان schema مقصوداً ومراجَعاً، وإلا أصلح التطبيق/المigration. حلّل فشلي API/company-scoped/backup-retain منفرداً. معيار القبول: `npm ci` ثم `npm run lint` ثم `npm test` = exit 0 في تشغيلين نظيفين ومتوازي/تسلسلي.
2. **P1 — سد PR gate للتطبيق:** أضف `pull_request` إلى Flutter checks أو job مستقل paths-filtered، واربط required checks بـ branch protection. معيار القبول: PR تجريبي يغير Dart ويشغّل analyze/test/build، وPR يكسر test يُرفض.
3. **P1 — جعل coverage قابلة للحكم:** أضف server coverage، وارفع Flutter LCOV وserver report كـ artifacts وPR summary، ثم ضع threshold baseline موثقاً. معيار القبول: انخفاض تحت الحد يفشل job، والـ run يحفظ التقرير.
4. **P1 — تثبيت release evidence:** اجعل production artifact upload إلزامياً لمسار الإصدار، وأضف SHA-256 وSBOM/attestation مرتبطة بالـ commit. معيار القبول: run release محفوظ يحتوي Web/APK expected targets وchecksums قابلة لإعادة التحقق.
5. **P1 — supply-chain checks:** أضف dependency review/secret scan/SAST وFlutter dependency audit مع versions/policies وfalse-positive fixtures. معيار القبول: كل فحص يفشل عند fixture مقصود ولا يسرب الأسرار.
6. **P2 — reproducibility:** pin action refs إلى SHAs، وثّق Node/Flutter/Java/Android SDK، احسم npm مقابل pnpm، ونفذ clean-room run من lockfiles. معيار القبول: نفس commit يعطي نفس dependency graph وartifacts الموصوفة.
7. **P2 — توسيع الاختبار ذي القيمة:** أضف iOS/device/integration/accessibility/network smoke حيث يلزم، ووسم ما هو غير قابل للتشغيل في CI.
8. **P3 — معالجة تحذيرات حجم الملفات:** قسّم الملفات الخمسة الكبيرة قبل تجاوز 500 أو وثّق استثناءات مبررة.

## الحكم النهائي

**FAIL (release gate).** أقوى دليل مانع هو فشل `npm test` المثبت والمتكرر: **9 failures من 102**، مع mismatch مؤكد بين migration count المتوقع 34 والفعلي 35. لا يجوز تحويل الحكم إلى PASS استناداً إلى نجاح lint أو release-guard tests فقط. بعد إغلاق P0 وإثبات Flutter على PR مع coverage/artifact evidence، يعاد التدقيق للحكم على CONDITIONAL أو PASS.
