# أمر المطوّر الثاني — استكمال الإغلاق الإنتاجي (ROUND-EXT)

## 0. خط الأساس الملزَم
`baseline_sha = 92b2f0dc7318f6e834462f1d9baa794b195c6ba1` على فرع `fix/v27-human-review-notes`.
قبل أي شيء: `git rev-parse HEAD` يجب أن يطابق هذا بالضبط، و`git status --porcelain` فارغ.
إن اختلفا: توقف، اكتب الفرق في `rounds/ext-<N>/BASELINE-MISMATCH.md`، وأبلغ. لا تُصلح ولا تُخفي.

البيئة المطلوبة: Linux، ذاكرة **≥8GB**، مساحة **≥20GB**، Flutter **3.47.8**،
جهاز فعلي واحد على الأقل، حساب خادم مخوّل + نطاق HTTPS، وصلاحية كتابة على
`yemenfasterb/Yemenfast11.11.2026` و`yemenfasterb/Yemenfast-closure-archive`.
املأ `ENV-READY.md` وأرفقه بأول دفعة قبل أي كود.

## 1. المهام المتبقية بترتيب التنفيذ

| # | task_id | title | blocking_dependency | environment_required | expected_evidence_path | expected_artifact_fields | acceptance_criteria |
|---|---|---|---|---|---|---|---|
| 1 | `PCM-BUILD-01` | إنتاج `main.dart.js` | لا شيء (يحتاج RAM) | مضيف ≥8GB أو `ubuntu-latest` | `rounds/ext-1/evidence/PCM-BUILD-01/` | `main.dart.js`, `main.dart.js.sha256`, `env.json{peak_rss_kb, ram_total_mb, flutter_version}` | ملف موجود + sha256 مطابق + حجم > 1MB + `exit 0` |
| 2 | `PCM-AST-02a` | إبطال ذاتي لـ`localAssistantServiceProvider` | لا شيء | محلي | `rounds/ext-2/evidence/PCM-AST-02a/` | `before.log` **فاشل**, `after.log` ناجح, `fix-diff.patch` | اختبار يفشل قبل الإصلاح ويمر بعده، بلا تعديل الاختبار |
| 3 | `PCM-SEC-01` | فجوة PII في السجل | لا شيء | محلي | `rounds/ext-3/evidence/PCM-SEC-01/` | `pii-logger-audit.md`, `test-run.log` | اختبار يثبت أن `phone/email/token` لا تظهر في السجل + المحاور التسعة تبقى خضراء |
| 4 | `PCM-QA-01` | مصفوفة النقر 26 صفاً | `PCM-BUILD-01` | متصفح Playwright على البناء | `rounds/ext-4/evidence/PCM-QA-01/row-<n>/` | `shot.png`, `aria.txt`, `exit_code.txt` | 26/26 صف بلقطة وقود خروج، لا صف بلا دليل |
| 5 | `PCM-AUTH-01` | أول حدث فشل بصمة على جهاز | جهاز فعلي | Android/iOS حقيقي | `rounds/ext-5/evidence/PCM-AUTH-01/` | `device.json`, `failure-event.log` | حدث فشل موثّق من جهاز، لا محاكي |
| 6 | `PCM-AUTH-02` | LOCAL ثم SYNC على مضيف معتمد | `PCM-AUTH-01` | جهاز + خادم | `rounds/ext-6/evidence/PCM-AUTH-02/` | `local.json`, `sync.json` | دورة كاملة على مضيف معتمد، لا Hybrid |
| 7 | `PCM-CHAT-01` | دردشة جهازين عبر خادم قائم | حساب مخوّل | جهازان | `rounds/ext-7/evidence/PCM-CHAT-01/` | `sender.json`, `receiver.json` | الرسالة تظهر مرة واحدة على الثاني وتبقى بعد إعادة التشغيل |
| 8 | `PCM-AST-02` | سحب إذن أثناء جلسة نشطة | جهاز | جهاز + خادم | `rounds/ext-8/evidence/PCM-AST-02/` | `revoke.log` | الإذن يُسحب فوراً ولا يعمل بعد إعادة البناء |
| 9 | `LEGACY-P0-LAN` / `FULL-DOMAIN` / `R23-11` | مزامنة جهازين وتعارضات | §6 | شبكة واحدة | `rounds/ext-9/evidence/` | `sync-a.json`, `sync-b.json`, `conflict.json` | سجل واحد لكل حدث، بلا تكرار بعد إعادة التشغيل |
| 10 | `LEGACY-R23-12` | HTTPS مصرّح | نطاق | نطاق + شهادة | `rounds/ext-10/evidence/` | `curl-headers.txt` | HSTS + TLS صالح + رؤوس أمنية |
| 11 | `LEGACY-P0-NATIVE-ANDROID/IOS` | بناء أصلي | جهاز | جهاز + Xcode | `rounds/ext-11/evidence/` | `apk-hash`, `ipa-hash` | يعمل على جهاز فعلي |
| 12 | `LEGACY-P0-BUSINESS-UI` / `R23-13` | دورة أعمال من الواجهة | §4 | بيانات المالك | `rounds/ext-12/evidence/` | `cycle.json` | دورة كاملة من الشاشات لا من الطرفية |
| 13 | `PCM-REL-02` | اعتماد الإصدار | كل ما سبق | المالك | `rounds/ext-13/evidence/` | `owner-approval.json` | توقيع المالك فقط |
| 14 | باقي `LEGACY-R23-*` و`LEGACY-UENTRY-*` و`SMART-ID-P1/P4` | بنود نقر/فحص | §4 | متصفح | `rounds/ext-14/evidence/` | كما في الصف 4 | لقطة + قود خروج لكل بند |

## 2. الملفات المحرّمة (مطابقة لـ`FORBIDDEN-FILES.txt` + إضافة)
لا تلمس: `app/lib/app/app.dart` (مقسّم)، `app_routes_part.dart` بلا إثبات `analyze`،
`docs/production-closure-master/TASKS.json` (يُعدّل بمراجعة المطوّر الأول فقط)،
`scripts/check-production-closure-master.mjs`، أي `guard*.ts` / `*policy*.ts`،
`repository_write_scope.dart`، `purchase_invoice_screen.dart` (مسار ما بعد الترحيل)،
أي اختبار قائم، أي `*.alabersqlite` داخل الكود، أي `.env` أو مفتاح أو توكن.

## 3. صيغة الدفع
- فرع لكل مهمة: `round-ext-<N>/<TASK-ID>` من `92b2f0d`.
- رسالة الالتزام: `[REXT-<N>][<TASK-ID>] <سطر واحد عما تغيّر>`
- كل التزام يحمل في نفس الدفعة `rounds/ext-<N>/evidence/<TASK-ID>/` + `acceptance_basis.json`.
- **ممنوع** الدفع إلى `main` أو `fix/v27-human-review-notes` مباشرة. الدفع إلى فرعك فقط.
- التزام واحد = مهمة واحدة. لا squash ولا دمج ذاتي.

## 4. الإشراف
المطوّر الأول يراجع كل دفعة قبل أي دمج. لا يُدمج شيء قبل مراجعة الأدلة والتقرير.
معايير الرفض: خط أساس مختلف، دليل من جولة سابقة، ملف محرّم معدّل، حارس مُضعَّف،
اختبار مُعدَّل ليمر، `acceptance_basis.json` ناقص الحقول، ادعاء قبول عتادي من محاكي.

## 5. تقرير كل دفعة (إلزامي)
`rounds/ext-<N>/ROUND-SUMMARY.md` + `EVIDENCE-MANIFEST.json` (SHA256 لكل ملف)
+ `REGRESSIONS.md` (ماذا انحدر وماذا بقي أخضر بأرقام) + `commit_sha`.
بلا هذه الأربعة تُرفض الدفعة.

## 6. شروط التوقف الإلزامية
توقف وأبلغ فوراً عند: تعديل ملف محرّم · إضعاف حارس · تعديل اختبار ليمر ·
إعادة استخدام دليل قديم · ادعاء قبول من محاكي · حذف ملف قبل حفظه في الأرشيف ·
رفع إلى `main` بلا موافقة المالك · إخفاق في مطابقة خط الأساس.

## 7. حدود النشر
**لا تبني نسخة الإصدار النهائي ولا تنشر.** لا APK/AAB/IPA موقّع، ولا نشر ويب/متجر،
ولا `publication=true`. المالك يفعل ذلك بعد اعتماد `PCM-REL-02`. مخالفة هذا = رفض الدفعة وإنهاء الإشراف.
