# R99 — إصلاح المانعين (analyze + source gate) — لا إغلاق بنود

الفرع: `fix/production-closure-round-074` · الأساس `490a6c7` · الرأس `9b0ca62`
`items_closed_this_round = 0` · `production_accepted = false` · `TASKS.json`: 0 سطر تغيير

## 1) flutter analyze — 5 → 0 (بلا إسكات وبلا استثناءات)
| المرحلة | النتيجة |
|---|---|
| قبل | 5 issues: 3 × `curly_braces_in_flow_control_structures` + 2 × `use_build_context_synchronously` |
| بعد الأقواس + `context.mounted` | 2 issues (السطران 89:20 و124:20) — الحارس كان «غير مرتبط» لأن الامتداد على `State` |
| بعد استخدام `mounted` الخاص بالـState | **`No issues found!` — EXIT 0** |

- `company_business_recovery_actions.dart`: أقواس عند 72 و109، وحارس `if (!mounted) return null;` قبل `showDialog` عند 89 وقبل `showDialog` الثاني عند 124.
- `company_profile_backup_actions.dart`: أقواس عند 63.
- صفر `// ignore`، صفر تعديل في `analysis_options.yaml` لهذه الخمسة.
- الاختبارات المتأثرة: `flutter test test/features/account/ test/core/permission_policy_test.dart` → **+155 الكل ناجح، EXIT 0**.

## 2) clean-product-source — 9 → 2 → 0
سياسة البوابة الجديدة (بدل تعطيل CI):
- الاختبارات في CI مسموحة (لم تعد خطأً).
- `flutter build apk --debug` مسموح.
- فقط `flutter build apk|appbundle` **بدون** `--debug` (أي release) هو المحكوم: يمنع trigger الدفع ويشترط موافقة صريحة (`ALABER_RELEASES_APPROVED` أو `ALABER_CANDIDATES_APPROVED`).

نتيجة: `passed = true`, `errors = 0`, `inspected_runtime_files = 1034`, **EXIT 0**.

اختبار ذاتي للسياسة:
| الحالة | مرفوض؟ |
|---|---|
| debug فقط + tests مع push | لا — مسموح |
| release بلا موافقة | نعم — `approval_missing` |
| release/appbundle على push | نعم — `release_on_push` |
| release + موافقة + workflow_dispatch | لا — مسموح |

## 3) CI — إزالة تجاوز Playwright
`closure-ci.yml`: حُذف `|| echo "pw_script_signature_mismatch"` واستُبدل بـ`set -euo pipefail` ثم `node scripts/acceptance/local-chat-web.cjs` بلا أي التفاف. لا `continue-on-error` في الملف. المطابقة الوحيدة المتبقية لكلمة `|| echo` هي سطر تعليق توضيحي، لا أمر.

## 4) البوابات (كل نتيجة من أمر هذه الجولة)
| البوابة | الأمر | النتيجة | EXIT |
|---|---|---|---|
| flutter analyze | `flutter analyze --no-pub` | No issues found | **0** |
| clean-product-source | `node scripts/check-clean-product-source.mjs` | passed=true, errors=0 | **0** |
| line-limits | `python3 scripts/check-line-limits.py` | 0 VIOLATION / 38 WARNING | **1** |
| اختبارات التطبيق (المتأثرة) | `flutter test test/features/account/ test/core/...` | +155 all passed | **0** |
| اختبارات الخادم | `npm test` | 1047/1047/0 | **0** |
| بوابة preview | `--mode preview` | software_open=36 | **1** |
| بوابة production | `--mode production` | 86 خطأ = 36 software_open + 50 acceptance_open | **1** |

## 5) تفسير 36 مقابل 87 (مُتعقَّب)
- `preview`: كل أخطائه `software_open` = 36، ولا خطأ آخر.
- `production`: يضيف طبقة القبول: 86 = 36 `software_open` + 50 `acceptance_open` (أولها `PCM-AUTH-01`, `PCM-AUTH-02`, `PCM-DB-083`).
- الرقم 87 السابق = نفس الصيغة مع `software_open = 37`؛ الفرق وحدة واحدة هي `PCM-AUTH-01` الذي أُغلق برمجيًا بقرار المالك. **لا تناقض في العدّاد**؛ كان قراءة عدّاد فرعي على أنه الإجمالي.

## 6) ما لم يُنفَّذ ولماذا
- **لم أبدأ PCM-CHAT-01 / PCM-AST-02**: شرطك «بعد اجتياز البوابات»، والبوابتان preview/production ما زالتا حمراوين (36 بندًا مفتوحًا).
- **لم أُغلق أي بند**، ولم أبنِ APK إصدارًا، ولم أمسّ `TASKS.json`.
- **line-limits ما زال EXIT 1** مع 0 انتهاك: السكربت يعدّ الملفات ≥450 سطرًا تحذيرًا ويفشل بها. لم أُخفّض العتبة ولا استثنيت ملفات — القرار قرارك (إعادة تكتيل 38 ملفًا، أو اعتماد العتبة، أو فصل التحذير عن الفشل).
- **حالة CI**: التشغيلان السابقان `45752438996` (490a6c7) و`45751405862` (152652d) انتهيا `failure`. التشغيل الجديد `45755513566` على `9b0ca62` **in_progress** وقت كتابة التقرير — لم أوقفه، ولم أعلن نجاحه.

## 7) الالتزامات
- `[R99][ANALYZE] Fix 5 lint issues: braces + State.mounted guards (no ignores)`
- `[R99][SOURCE] Gate release builds only; allow CI tests and debug APK`
- `[R99][CI] Fail closed on Playwright acceptance (remove bypass)`
الرأس المحلي = البعيد = `9b0ca6251a34f585bdf31106ee86418d61deb0df`.

## 8) الموانع المتبقية
1. 36 بندًا `software_complete=false` → البوابتان حمراوان (متوقع، لا إغلاق في R99).
2. `line-limits` EXIT 1 على 38 تحذيرًا بلا انتهاك — يحتاج قرارك.
3. CI الجديد لم يُثبت نجاحه بعد (in_progress)، والتشغيلان السابقان فشلا.
4. صور الواجهة/النقر الحيّ ليست دليل إغلاق إنتاج — `production_accepted` يبقى `false`.
