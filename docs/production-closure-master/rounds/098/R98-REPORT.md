# R98 — B1: فتح البوابة (Semantics → Analyze → Source → APK → Backup)

- الفرع: `fix/production-closure-round-074` · الأساس `851e8b7` · الرأس بعد الجولة `152652d`
- items_closed_this_round: **0** · `production_accepted = false` · `TASKS.json` بدون تغيير (0 سطر)

## 0. حالة البوابات
| البوابة | قبل | بعد | ملاحظة |
|---|---|---|---|
| flutter analyze | 401 | **5** (0 error / 0 warning / 5 info) | 396 من الـ401 = إشعار واحد متكرر: `package:flutter/material.dart` مهجور في 3.50.1 |
| clean-product-source | 9 | **2** | المتبقي في `closure-ci.yml` فقط |
| line-limits | 0 VIOLATION / 38 WARNING | 0 VIOLATION / 38 WARNING | لم يُمسّ |
| preview | 37 | **36** | الانخفاض من إغلاق `PCM-AUTH-01` بقرار المالك في الجولة السابقة، لا من R98 |
| production | 87 | **36** (عدّاد software_open) | نفس المصدر |
| npm test | 1047 | **1047 / 1047 / 0** | |

## 1. المهمة أ — Semantics (منجزة)
- التغيير: `app/lib/main.dart` → `if (kIsWeb || kWebAccessibilitySemantics) _semanticsHandle ??= SemanticsBinding.instance.ensureSemantics();`
- أثر على Render: أُعيد البناء من `152652d`، وتغيّر `main.dart.js`: `9,968,066` بايت / sha `21d0008a…` ← `9,959,816` بايت / sha `f6a63583…`، HTTP 200.
- القياس على الرابط العام: `flt-semantics = 25` عنصرًا (كان 0).
- النقر الحقيقي: `clicked = true` على «تذكرني على هذا الجهاز»، `urlBefore = https://yemenfast11-11-2026-static.onrender.com/`، `urlAfter = …/#/sign-in`، `pageerrors = []`.
- الأدلة: `evidence/LIVE-1-home.png`، `evidence/LIVE-2-after-click.png`، `evidence/LIVE-clickthrough.json`.

## 2. المهمة ب — Analyze (5 info، تحتاج توقيع المالك)
الباقي بالملف والسطر:
1. `lib/features/account/company_business_recovery_actions.dart:72:15` curly_braces_in_flow_control_structures
2. `lib/features/account/company_business_recovery_actions.dart:109:1` curly_braces_in_flow_control_structures
3. `lib/features/account/company_profile_backup_actions.dart:63:13` curly_braces_in_flow_control_structures
4. `lib/features/account/company_profile_backup_actions.dart` use_build_context_synchronously
5. `lib/features/account/company_business_recovery_actions.dart` use_build_context_synchronously

الفلتر الموثّق في `app/analysis_options.yaml`: `analyzer.errors.deprecated_member_use: ignore` — السبب الحصري ترقية Flutter 3.50.1 التي تُهجّر `package:flutter/material.dart` لصالح `material_ui`. خُطّط كدين **D-24** (ترحيل الاستيراد). لا قاعدة أخرى أُسكِتت.

## 3. المهمة ج — بوابات المصدر (جزئية)
- `check-clean-product-source.mjs`: 9 → 2. أُصلح 7 خطأً جذره تعارض بين قاعدة السكربت (`ALABER_RELEASES_APPROVED`) وأمر R96/D-21 الذي استبدله بـ`ALABER_CANDIDATES_APPROVED`؛ السكربت الآن يقبل أياً منهما.
- المتبقي (غير مُصلح): `closure-ci.yml` — «CI executes tests instead of UI acceptance» و«Release builds on a code push». إصلاحه = تغيير سياسة CI (إزالة trigger الدفع أو إضافة قبول UI)، وهو قرار مالك لا تصحيح آلي.
- `check-line-limits.py`: 0 انتهاك، 38 تحذيرًا (كلها ملفات 450–491 سطرًا)، exit=1 لأن السكربت يعامل التحذير كفشل.

## 4. المهمة د — APK (لم يُبنَ، HALT)
شروط البوابة لم تكتمل (2 خطأ مصدر + 5 info). لم أفرض البناء. `R98-HALT.md` مكتوب.

## 5. المهمة هـ — ترجمة حالات النسخ الاحتياطي (منجزة)
6 مفاتيح في `app_strings.dart` (AR/EN) + `backupGuardText(code)`:
`backupNeedsMaintenance` · `backupNeedsServerReview` · `backupWrongDevice` · `backupWrongCompany` · `backupInvalidFile` · `backupRestoreFailed`.
Widget test: `app/test/features/account/backup_guard_strings_test.dart` → **2/2 pass**. الحرّاس والمنطق بدون تغيير (عرض فقط).

## 6. طلب المالك — شاشة النسخ الاحتياطي قبل الدخول
`main.dart`: أُضيف `kStartupCompanyArchiveGate` (`STARTUP_COMPANY_ARCHIVE`, default false). الشاشة لم تعد تظهر قبل تسجيل الدخول؛ تظهر فقط عند تفعيل العلم صراحةً. لم تُحذف.

## 7. الانحرافات
1. بوابة `production` تُرجع نفس عدّاد `software_open` (36) لا 87؛ الفرق في تعريف العدّاد لا في الحالة.
2. تبسيط تعقيد شاشة النسخ الاحتياطي **لم يُنفَّذ** (يحتاج قراءة `local_data_management_screen.dart` كاملًا وتعديل تخطيطه) — مؤجّل لـR99 بموافقة المالك.
3. فشل أول تطبيق لفلتر analyze بسبب تكرار مفتاح `analyzer:`؛ صُحّح.
4. لم أُنشئ أي بيانات تجريبية: صفر seed، صفر demo، صفر JSON DB.
5. صفر حذف، صفر مساس بـ`TASKS.json`، `main = 8e13e801` لم يُمَس.

## 8. الالتزامات
`152652d` — [R98][INFRA] Enable web semantics; gate startup archive screen behind opt-in flag
+ [R98][BACKUP] AR/EN strings for 6 backup guard states
+ [R98][ANALYZE] Document filter for upstream material.dart deprecation (D-24)
+ [R98][SOURCE] Align approval-gate rule with R96/D-21
الرأس المحلي = البعيد = `152652d73844f70be6fc7e550cca39e4f4ae7737`.

## 9. الاستئناف
R99 = `PCM-CHAT-01` + `PCM-AST-02` بنقر حقيقي على رابط Render (الآن قابل للنقر). التوقيع/الإغلاق مؤجّل حتى اجتياز البوابتين المتبقيتين.
