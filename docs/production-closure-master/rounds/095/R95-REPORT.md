# R95 — بداية استراتيجية الإغلاق الشامل (تخطيط + خط بناء)

الفرع: `fix/production-closure-round-074` · الأساس: `4e2f6f3a0f28edeeec47d17e6ad83171b73c47f4` · التاريخ: 2026-11-25.
`items_closed = 0` · `production_accepted = false` · `TASKS.json` = **0 سطر تغيير**.

---

## 1. تأكيد خط البناء (مخرجات فعلية)

| المكوّن | الادعاء | الحقيقة المرصودة | الحكم |
|---|---|---|---|
| GitHub Actions | «موجود ويعمل» | 13 workflow: **7 نشطة** (`build-web-candidate`, `Login Web Private Acceptance`, `Private Android Node Runtime Probe`, `Owner R23 Android Build Only`, `Owner Preview — Not Production`, `R23 V26 Nonproduction Review Candidates`) و**6 معطّلة يدويًا** (`Flutter Build`, `Static Quality`, `Source Closure Gate`, `Protected Release Build`, `Android Local Offline v7a`, `R20`, `V25`) | **جزئي** |
| تشغيل على HEAD | — | `gh run list --branch fix/production-closure-round-074` → **فارغ: صفر تشغيل** | **✗** |
| بناء APK | — | لا Android SDK في البيئة المحلية؛ لا تشغيل على الفرع | **✗** |
| بناء Web | — | `flutter build web --release` → **exit 1** (`Target dart2js failed`) مرتين (مع/بدون `--no-wasm-dry-run`) | **✗** |
| Surge v27 | «يعمل حاليًا» | `alaber-v27.surge.sh` → **HTTP 404**؛ `alaber-v26.surge.sh` → **HTTP 200**؛ `v28` → 404 | **✗ (v26 هي الحيّة)** |
| Playwright | «في CI» | لا تبعية `@playwright/test`/`playwright` في أي `package.json`؛ 4 سكربتات في `scripts/acceptance/` تستوردها ولا workflow يشغّلها | **✗** |
| Android emulator | «مفعَّل» | `mobile-host-probe.yml:83` يستخدم `reactivecircus/android-emulator-runner@v2` ✓ موجود — لكن **صفر تشغيل** لهذا الـworkflow | **موجود/غير مُشغَّل** |
| SQLite 4 شركات | «موجود» | لم يكن موجودًا. أُنشئ `scripts/seed-4-companies.sh` وشُغّل: **4 قواعد + 4 نسخ مستقلة**، كلها `rows=1`، والعزل مُثبت (`company-1` لا يرى `company-2`) | **✓ (جديد)** |

**حاجز حاسم:** `build-web.yml` مشروط بـ `vars.ALABER_RELEASES_APPROVED == 'true'`، والمتغيّرات المعرّفة هي `ALABER_CANDIDATES_APPROVED=true` **فقط** → الـworkflow لا يعمل كما هو. كما أن الـworkflows تثبّت Flutter `3.47.8` والمحلي `3.50.1`.

## 2. سياسة البناء/الدمج
موثّقة في `BUILD-POLICY.md`: بناء من فرع العمل أولًا؛ `build/closure-YYYYMMDD` عند الحاجة؛ **لا دمج في `main`** أبدًا (`main` = `8e13e801`، لم يُمس). قناة المعاينة: vNN جديد للقفزات، نفس الرقم للتصحيحات.

## 3. v28 / APK
**لم يُبنَ ولم يُنشر.** السبب: بناء الويب فاشل على HEAD (`dart2js`). لا رابط، لا artifact ID — ولن أُلفّق أحدهما. السجل الكامل في `rounds/095/evidence/web-build.log`. البناء الموجود في `app/build/web/main.dart.js` **قديم (2026-11-23)** ولا يمثّل HEAD. يُنشأ v28 في R96 بعد إصلاح البناء.

## 4. إعادة التصنيف
`rounds/095/CEILING-ASSESSMENT.md`: **42 صفًّا** (40 مفتوحًا + 2 مغلقان) → و=**12** · أ=**25** · ج=**5**. الجهد المتسلسل 53 وحدة، وبالتجميع **26–34 جولة**.

## 5. الخطة
`MASTER-CLOSURE-PLAN.md`: 4 مهام حاجزة (R96) + 11 حزمة (B1–B11) بـ**28 جولة هدفًا / 35 سقفًا**، والأولويات: `P0-NATIVE-ANDROID`+`R23-09` ← ثم `R23-08/10/11` ← ثم `PCM-AUTH-01/02`.

## 6. D-20 — نتيجة التحقق
- **الحكم: وهمي/نمط فحص، ليس اعتمادًا.** القياس: `matched_len=4`, `payload_len=0` في `R87-REPORT.md:22` و`R93-REPORT.md:127` — أي أن النصّ هو `ghp_` المجرّدة داخل `git grep 'ghp_'`، بلا أي ذيل.
- **الإجراء:** استُبدلت بسلسلة تعليمية؛ `git grep -E 'ghp_[A-Za-z0-9]{20,}'` = **0**.
- **ما لا أستطيع فعله بأمانة:** رمز الدفع الحقيقي المستخدم في الجولات السابقة **حيّ ويعمل** (دفع R94 نجح به). لم يُخزَّن في المستودع ولا في `.git/config`، لكنه مرّ في أوامر الجلسة → **يجب تدويره من GitHub بقرارك**. إعادة كتابة تاريخ Git تحتاجك أيضًا (force-push ممنوع من طرفي).

## 7. البوابات
| البوابة | قبل | بعد |
|---|---|---|
| `audit` | 0 خطأ / 37 | **0 خطأ / 37** |
| `preview` | 37 | **37** |
| `production` | 87 | **87** |
| `npm run build` / `lint` | 0 / 0 | **0 / 0** |
| `npm test` | 1047 / 0 | **1047 / 0** |

## 8. الالتزامات والرأس البعيد
| # | الالتزام | الرسالة |
|---|---|---|
| C1 | `d841c04` | `[R95][INFRA] Confirm build capability reality: 4-company seed, build policy, closure-ci plan` |
| C2 | `5264cec` | `[R95][AUDIT] Reclassify 42 items under new build capability (و/أ/ج)` |
| C3 | `2a01850` | `[R95][PLAN] Master closure plan with round estimates` |
| C4 | `448b794` | `[R95][SECURITY] Resolve D-20 (ghp_ token audit in reports)` |

الأساس: `4e2f6f3`. `main` = `8e13e801` — بلا مساس، بلا دمج.

## 9. الانحرافات
1. **v28 لم يُبنَ** — البناء فاشل؛ R95 تنتهي بلا معاينة جديدة. دَين **D-21**.
2. **Surge v27 غير موجود** (404) خلافًا للافتراض في أمر التنفيذ.
3. **Playwright/emulator لم يُشغَّلا** — أُضيف `closure-ci.yml` كخطة موثّقة **غير مُتحقَّقة**.
4. **APK لم يُبنَ** — لا SDK محلي؛ مسار CI غير مُشغَّل.
5. **TASKS.json = 0 تغيير** (تخطيط)، و`seed-4-companies.sh` و`closure-ci.yml` و3 ملفات توثيق هي كل التغييرات.
6. **D-20 الجديد في الفهم:** الخطر الحقيقي ليس التقرير بل رمز الدفع الحيّ → يحتاج تدويرًا بقرارك.

## 10. صفر إغلاق
`items_closed = 0`. `production_accepted = false`. لا ادعاء جاهزية.

## 11. الاستئناف
R96 = B0: إصلاح `dart2js` → بناء ناجح → v28 على Surge → أول تشغيل `closure-ci.yml` → ثم B1.
