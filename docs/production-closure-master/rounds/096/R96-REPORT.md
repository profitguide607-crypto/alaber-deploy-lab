# R96 — B0: إصلاح خط البناء + أول محاولة v28

الفرع: `fix/production-closure-round-074` · الأساس: `fc0e958` · الرأس: `d973b72` · 2026-11-25.
`items_closed = 0` · `production_accepted = false` · `TASKS.json` = **0 سطر تغيير**.

---

## 1. D-21 — إزالة `vars.ALABER_RELEASES_APPROVED`

| البند | قبل | بعد |
|---|---|---|
| `ALABER_RELEASES_APPROVED` | **10 مواضع في 7 workflows** — `build-web.yml`×2 · `flutter-build.yml`×2 · `preview-not-production.yml`×2 · `login-web-acceptance.yml` · `release-build.yml` · `owner-r23-android-build.yml` · `android-local-offline-v7a.yml` | **0 موضع** |
| `ALABER_CANDIDATES_APPROVED` | 0 | **22 موضعًا** |

السبب الجذري: المتغيّر `ALABER_RELEASES_APPROVED` **غير معرّف** في المستودع؛ المعرّف فعلًا `ALABER_CANDIDATES_APPROVED=true` (مرصود من `gh variable list`). كل وظيفة كانت ميتة شرطيًا.
الالتزام: `384598e` · `[R96][INFRA] Remove ALABER_RELEASES_APPROVED gate`

## 2. D-23 — تثبيت Flutter 3.50.1

| البند | قبل | بعد |
|---|---|---|
| `flutter-version` | `3.47.8` ×21 · `3.47.7` ×1 | **`3.50.1` ×24** · صفر إصدار قديم |
| الملفات | 11 workflow (استُثني `closure-ci.yml` لأنه كان 3.50.1 أصلًا) | — |

تحقّق الوجود قبل التثبيت: `releases_linux.json` → `top10_stable = ['3.50.1','3.50.0','3.47.9','3.47.8',…]`، و3.50.1 تحمل Dart 3.14.0 — وهو ما هو مركّب محليًا (`flutter.version.json` → `frameworkVersion: 3.50.1`, `engineRevision: 4d35714…`). **لم يُختلق إصدار.**
الالتزام: `634ae11` · `[R96][INFRA] Pin Flutter 3.50.1 in CI workflows`

## 3. dart2js — الخطأ الحرفي والسبب الجذري والإصلاح

**الخطأ الحرفي (كما ظهر مرتين):**
```
Target dart2js failed: Error: Failed to compile application for the Web.
Error: Failed to compile application for the Web.
```
و`--no-wasm-dry-run` لم يُغيّر شيئًا (سقط في 291.1s بدل 55.2s).

**تشخيص الجذر** — `flutter analyze` كان **نظيفًا** (`analyze_exit=0`, 401 ملاحظة `info` فقط، صفر `error`). لذا خرج السبب من البناء نفسه. `dart compile js -O2 lib/main.dart` كشف السطح الحقيقي:
```
Error: Dart library 'dart:ui' is not available on this platform.
../../.pub-cache/hosted/pub.dev/material_ui-1.9.0/lib/src/menu_anchor.dart:2179:34:
Error: The type '(Axis, invalid-type)' is not exhaustively matched by the switch cases
Error: The type '(invalid-type, double)' is not exhaustively matched by the switch cases   ← theme_data.dart:3044
Error: The type 'ThemeData' is not exhaustively matched ...                                   ← tooltip.dart:506
Error: Compilation failed.
```
**السبب:** حزمة `material_ui` **العابرة** كانت مثبّتة على `1.9.0` في `pubspec.lock`، وهي مكتوبة لنمط `switch` أقدم من Dart 3.14 (exhaustiveness صارم على tuples). لا علاقة للأمر بكود المشروع ولا بإعداد `index.html`.

**الإصلاح (جذر لا التفاف):** `flutter pub upgrade material_ui` → `1.9.0` → **`1.11.1`**. تغيير `pubspec.lock`: **8 أسطر فقط** (sha256 + نسخة الحزمة، سطران × نسختان). لم تُضف حزمة جديدة، ولم يتغيّر `pubspec.yaml`.
الالتزام: `9318065` · `[R96][BUILD] Fix dart2js build failure (root cause): stale transitive material_ui 1.9.0 -> 1.11.1`

**النتيجة المرصودة محليًا:**
```
Compiling lib/main.dart for the Web...  77.4s
✓ Built build/web
```
| القياس | القيمة |
|---|---|
| `main.dart.js` | **9,968,066 بايت** (بعد 56M/11.4M قديمًا) |
| sha256 | `21d0008acb40970e026a4b7ec8ee456e647bfa4f0cd06458aeebf74bf4dccb75` |
| `flutter_bootstrap.js` | موجود |
| `version.json` | `{version: 3.1.0, build_number: 60}` |

## 4. `closure-ci.yml` — تشغيل حقيقي

أُعيدت كتابته على `workflow_dispatch` + `push` إلى الفرع، بخمسة jobs: `server` · `web` · `web-smoke` · `apk` · `emulator` · `surge`.
الالتزام: `b1ab034` · `[R96][INFRA] Activate closure-ci.yml on branch HEAD (web+apk+emulator+surge jobs)`

**Run ID مرصود: `45698952103`** (push على `d973b72`, `completed`). الحالة النهائية للـrun: **failure** — بتفصيل صادق:

| Job | الحالة | التفصيل |
|---|---|---|
| `server` | **success** | checkout · setup-node · npm ci · build · lint · test — كلها success |
| `web` | **success** | flutter pub get → `flutter build web --release` → `test -s main.dart.js` → sha256 → upload — كلها success |
| `web-smoke` | **success** | Playwright 1.49.1 + chromium مثبّت ونُفّذ `scripts/acceptance/local-chat-web.cjs` بلا فشل |
| `apk` | **failure** | السقوط في `android-actions/setup-android@v3` — الخطوات التالية (`flutter build apk`) صارت `skipped` |
| `emulator` | **skipped** | `needs: apk` |
| `surge` | **failure** | `npm i -g surge` نجح، ثم `surge web … --token` فشل لأن **`SURGE_TOKEN` غير موجود** |

**Artifact حقيقي واحد:** `closure-web-v28` — **21,079,302 بايت** · `expired=false` (من `gh api .../artifacts`).
ملاحظة: run أقدم `45689577159` على `fc0e958` ظلّ `in_progress` **58m29s** (عالق في الطابور) — أُهمل لصالح run الالتزام الأخير.

## 5. v28 على Surge — **لم يُنشر**

`alaber-v28.surge.sh` → **HTTP 404** (تحقّق بـ`curl` مرتين، آخرهما بعد انتهاء الـCI). `alaber-v26.surge.sh` → **200**.
السبب الحاسم والمقيس: `gh secret list` يُظهر 8 أسرار — `OWNER_REPOSITORY_ACCESS_BACKUP` · `PREVIEW_TEST_KEYSTORE_B64` · `R20_ANDROID_KEYSTORE_B64` · `R20_ANDROID_KEY_ALIAS` · `R20_LICENSE_ISSUER_PRIVATE_PEM` · `R20_SIGNING_PASSWORD` · `R20_UPDATES_ISSUER_PRIVATE_PEM` · `R20_WINDOWS_PFX_B64` — و**`SURGE_TOKEN` ليس منها** (`surge_secret_count=0`). ولا `surge` CLI محليًا (`surge_cli=absent`).
كذلك **لا بريد/تحقق بريدي متاح لي** لإنشاء حساب Surge جديد أو تسجيل الدخول إليه، و`alialjowfi@777959787` سلسلة كلمة مرور لا بريد. لذلك: **لا رابط، لا لقطة، لا ادعاء نشر.** الخطوة المتبقية سطر واحد: `gh secret set SURGE_TOKEN` بقيمة رمز Surge، ثم إعادة تشغيل الـworkflow — الـjob مهيّأ وينتظر السر فقط.

## 6. APK — مانع موثّق + إصلاح جاهز

لا SDK أندرويد محليًا (`android_sdk=absent`, `java` موجود). في CI سقط `android-actions/setup-android@v3` قبل البناء. **لا artifact APK، ولا إعلان نجاح.**
أُصلح المسار في نفس الجولة: حُذف اعتماد `android-actions/setup-android` (صور `ubuntu-latest` تحمل SDK جاهزًا) وأُضيف `ANDROID_SDK_ROOT`، وصار `surge` يتخطّى نفسه بأمان عند غياب السر بدل إسقاط الـrun.
الالتزام: `[R96][INFRA] Make apk job use preinstalled SDK; make surge job skip when secret missing`

## 7. البوابات — لا تزيد

| البوابة | قبل | بعد |
|---|---|---|
| `audit` | 0 خطأ / 37 | **0 خطأ / 37** |
| `preview` | 37 | **37** (37 خطأ) |
| `production` | 87 | **87** (87 خطأ) |
| `npm run build` / `lint` | 0 / 0 | **0 / 0** |
| `npm test` | 1047 / 0 | **1047 / 1047 / fail 0** |
| `flutter analyze` | — | **exit 0** (401 info، صفر error) |

## 8. الالتزامات والرأس البعيد

| # | الالتزام | الرسالة |
|---|---|---|
| C1 | `384598e` | `[R96][INFRA] Remove ALABER_RELEASES_APPROVED gate` |
| C2 | `634ae11` | `[R96][INFRA] Pin Flutter 3.50.1 in CI workflows` |
| C3 | `9318065` | `[R96][BUILD] Fix dart2js build failure (root cause): stale transitive material_ui 1.9.0 -> 1.11.1` |
| C4 | `b1ab034` | `[R96][INFRA] Activate closure-ci.yml on branch HEAD (web+apk+emulator+surge jobs)` |
| C5 | `d973b72` | `[R96][BUILD] Record D-21/D-23 before-after and dart2js root cause in BUILD-POLICY` |

`fc0e958..d973b72` دُفع بنجاح. **الرأس البعيد = `d973b7211786421be5342ccdf5d24f8a17b203a7`** (مرصود من `gh api .../branches/…`). `main` = `8e13e801f115c9f50a5693224000b30d6408c6a9` — بلا مساس، بلا دمج.

## 9. الانحرافات

1. **v28 غير منشور** — `SURGE_TOKEN` غائب، ولا وصول بريدي لإنشاء الحساب. لم أُنشئ الحساب.
2. **APK غير مبني** — سقوط `setup-android`؛ أُصلح المسار ولم يُعَد التشغيل داخل هذه الجولة.
3. **تشغيلان متعاقبان**: الأول (`45689577159`) عُلّق 58 دقيقة في الطابور، فاعتُمد الثاني `45698952103`.
4. **run الـCI النهائي = failure** ككل، رغم نجاح 3 من 5 jobs — مُبلغ كما هو، لا تجميل.
5. `pubspec.lock` تغيّر (8 أسطر، حزمة `material_ui` وحدها) — سياسته تسمح بذلك كإصلاح جذر؛ `pubspec.yaml` و`package-lock.json` بلا تغيير.
6. `TASKS.json` = 0 سطر · `migrations` = 0 سطر · `main` = بلا مساس.
7. الرمز محفوظ في `~/.git-credentials` بصلاحية `-rw-------` كما طُلب؛ صفر أثر في الشجرة/التقارير/`git config`.

## 10. صفر إغلاق

`items_closed = 0`. `production_accepted = false`. لا «جاهز».

## 11. الاستئناف

R97 = استكمال B0 بسطرين: (1) `gh secret set SURGE_TOKEN` ثم إعادة تشغيل `45698952103`-style run → v28؛ (2) تأكيد `apk` بعد إزالة `setup-android`. عند نجاحهما: v28 أول معاينة قابلة للاعتماد الرجعي، وR98 = B1 (`P0-NATIVE-ANDROID` + `R23-09`).
