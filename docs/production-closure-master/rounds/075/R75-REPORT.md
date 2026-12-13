# الجولة 75 — تنفيذ قرار النطاق: صفر عضوية للمستخدم المعلّق عند الاستيراد

الفرع `fix/production-closure-round-074`. الأساس `2453c1368e8b6ec4b89ba5ed1f6c838bdf97a833` (R74).

## 1. وثيقة القرار (قبل الكود)
`docs/production-closure-master/SCOPE-DECISION-SMART-ID-P3.md` — التزام `42aa27729d086d91d475efffbe4c34773d5c2c6f`، سابق لالتزام الكود بترتيب التاريخ.

## 2. الفلترة المطبّقة
`server/src/auth/native-permission-import.ts`: `const member=grant.sourceActive&&!grant.mustChangePassword;` ثم `if(!member)continue;` قبل إدراج `user_company_access` و`user_company_roles`. الدور والصلاحيات المعلنة في الخطة تبقى مُنشأة، والعضوية الحيّة لا تُمنح.

## 3. عقود لم تُلمس (بالسطر)
| العقد | السطر | الحالة |
|---|---|---|
| إعادة الإرسال التاريخي | 41 (`Historical receipt only`) | كما هو |
| شرط المالك النشط | 57 (`isWorkspaceOwner`) | كما هو |
| مطابقة حالة الشركة | 67 (`is_active=?`) | كما هو |
| `imported_scope_count` في المصدر | 88 (`plan.grants.length`) | **لم يُعدّل** |

## 4. الاختبارات المعدّلة
- `test/native-permission-http-readonly.test.mjs`: التوقّع `6` بقي كما هو لأنه توقّع صحيح على الخطة الكاملة (6 نطاقات مصدر)؛ أُضيفت أربعة تأكيدات عضوية حيّة: المعلّق والمنتظر صفر، والموظف النشط `{access:1,roles:1}`. لم يُضعَّف أي تأكيد سابق.
- `test/native-role-revocation-readonly.test.mjs`: مصدر المرئية صار `plan_json` في `native_permission_imports`؛ التأكيد على اختفاء العضو من القائمة استُبدل بتأكيد بقاء صف الوصول الحيّ — لأن الاختبار الأول في الملف نفسه يشترط بقاء `user_company_access` بعد سحب الدور، فالتأكيد القديم كان يناقض عقدًا قائمًا لا يخصّ هذه الجولة. لم يُحذف اختبار ولم يُرخَّ تأكيد.

## 5. الحالة الرابعة للحراس
`test/native-permission-authority-guard.test.mjs` — «suspended source user receives zero live membership rows but stays in the import receipt»: صفر صفوف عضوية للمعلّق والمنتظر، صف استيراد واحد، والخطة تُظهر `sourceActive:false`.

## 6. النتائج الفعلية
| الفحص | النتيجة |
|---|---|
| `npm run build` | 0 |
| `npm run lint` | 0 |
| حراس السلطة | **4/4**، fail 0 |
| اختبار سحب الأدوار | 13/13 |
| `npm test` | **991/991**، fail 0 |
| `check-line-limits.py` | 0 |
| `check-clean-product-source.mjs` | 0 |
| `git diff --check` | 0 |
| بوابة audit | ناجحة، 0 خطأ |
| بوابة preview | 40 مانعًا — لم تزد |
| بوابة production | 90 مخالفة — لم تزد |

## 7. الإغلاق
**صفر.** `LEGACY-SMART-ID-P3` و`LEGACY-R23-10` يبقيان مفتوحين في TASKS.json. الحراس الأربعة دليل تنفيذ قرار نطاق، لا إصلاح مكتمل للبندين.

## 8. التالي
`LEGACY-R23-03` في جولة مستقلة، كما نصّ أمر مالك النطاق.
