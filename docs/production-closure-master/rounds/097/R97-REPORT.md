# R97 — B0.5: قنوات البناء (APK + v28) — نسخة نهائية بعد الدفع

الفرع `fix/production-closure-round-074` · الأساس `9192f4d` · الرأس `a7c53182895ecaf6a5a806250c281336b687379d` · 2026-11-25.
`items_closed = 0` · `production_accepted = false` · `TASKS.json` = **0 سطر تغيير** · `main` = `8e13e801` (لم يُمس).

## 1. الدفع — نجح

| البند | النتيجة |
|---|---|
| `gh api user` | `yemenfasterb` |
| مدى الدفع | `9192f4d..a7c5318` → `push_exit=0` |
| الرأس البعيد | `a7c53182895ecaf6a5a806250c281336b687379d` = الرأس المحلي (مطابق) |
| `git remote get-url origin` | نظيف: `https://github.com/yemenfasterb/Yemenfast11.11.2026.git` |
| توكن في الشجرة | `0` (`git grep 'ghp_[A-Za-z0-9]{20,}'`) |

الرمز استُخدم في متغيّر بيئة ومساعد مؤقّت `-c credential.helper` فقط؛ لم يُكتب في أي ملف أو commit أو remote أو تقرير.

## 2. APK — **نجح** (artifact حقيقي)

| المحاولة | Run | نتيجة job `apk` | السبب الحقيقي |
|---|---|---|---|
| 1 | `45719832159` | ❌ | `AGP 9.1.0 < 9.1.1` (الحد الأدنى لـFlutter 3.50.1) |
| 2 | `45721034533` | ❌ | بعد رفع AGP: `Could not receive a message from the daemon` (موت Gradle daemon أثناء `assembleDebug`, 540s) |
| 3 | `45722436223` | ✅ | `org.gradle.jvmargs=-Xmx3g -XX:MaxMetaspaceSize=768m` + `workers.max=2` |

- artifact: **`closure-apk-debug`** · الحجم **118,045,311 بايت** · id `15073012978` · run `45722436223`
- run URL: https://github.com/yemenfasterb/Yemenfast11.11.2026/actions/runs/45722436223
- الإصلاحات المُلزِمة: `app/android/settings.gradle.kts` (AGP 9.1.0→9.1.1)، `app/android/gradle.properties` (ذاكرة الحدّ).

## 3. Web — بُني، لكن **لا رابط عام**

| القناة | النتيجة | السبب المرصود |
|---|---|---|
| بناء الويب في CI | ✅ | job `web` success · `web-smoke` success |
| artifact | ✅ | **`closure-web-v28`** · 21,079,302 بايت · id `15072902610` |
| GitHub Pages (تمكين) | ❌ HTTP 422 | «Your current plan does not support GitHub Pages for this repository» — المستودع private على خطة مجانية |
| push إلى `gh-pages` | ❌ | «Please make sure you have the correct access rights and the repository exists» |
| Surge | ⏭ متخطّاة | `SURGE_TOKEN` غير موجود → الـjob سجّل «skipping publish (no fake success)» وخرج 0 |
| Render | ⏭ | لا مفتاح API؛ التسجيل يحتاج تحقّق بريدي وCAPTCHA |
| محلي (بديل) | ✅ | `http_index=200` · zip `rounds/097/preview/v28-web.zip` · sha256 `03220fe4dd2e99888bf20aaf59ae0c5856a5f4b70f37209506cfbfb12f49a297` |

**الخلاصة الصادقة:** الويب مبني ومخزَّن كـartifact، ولا يوجد رابط عام يعمل — Pages محجوب بخطة الحساب، وSurge بلا توكن. لا يُعلن رابط لم يعمل.

## 4. إعادة التسمية `yemen-fast` — مؤجَّلة

لا نشر عام حدث، فلا شيء يُعاد تسميته. تُنفَّذ عند أول نشر ناجح (Surge token أو ترقية Pages). لم يُمسّ v25/v26 (لا حذف، ولا وصول).

## 5. الفحوص

| الفحص | النتيجة |
|---|---|
| `npm run build` / `npm run lint` | `0` / `0` |
| `npm test` | 1047 · pass 1047 · fail 0 |
| audit | exit `0` · errors `0` · `software_open: 37` · `production_ready: false` |
| preview / production | exit `1` · errors `37` / `87` |
| job `server` في CI | ✅ success |
| job `emulator` | in_progress (تقنيًا لم يُثبت بعد) |

## 6. الانحرافات

1. `gh-pages` لم يُدفَع — صلاحية/خطة، والفرع غير موجود على البعيد.
2. لا رابط ويب عام.
3. `emulator` لم يكتمل عند كتابة التقرير.
4. لقطات البناء السابقة تظهر نصوصًا مربّعة (خط عربي غائب في الحاوية) — لا تُثبت الخطوط.
5. لا حذف لأي فرع/ملف/artifact.

## 7. الاستئناف

R98 = B1 (`P0-NATIVE-ANDROID` + `R23-09`). لإتاحة رابط ويب عام يلزم أحد: `SURGE_TOKEN` في Secrets، أو ترقية Pages، أو حساب Render.
