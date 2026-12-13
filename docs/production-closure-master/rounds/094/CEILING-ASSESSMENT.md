# R94 — تقييم السقف البرمجي (Software Ceiling)

الفرع `fix/production-closure-round-074` · الأساس `30016aa802ce67ee6c8eb0388321316c43dd053b` · 2026-11-25

## 1. البنود الثلاثة المصنَّفة software-only في R88
| البند | R88 | الحالة الفعلية بعد R94 | الحكم |
|---|---|---|---|
| `PCM-SEC-01` | software-only · 1 جولة | `software_complete=true` (R90). `production_accepted=false`: يحتاج لقطة بيئة إنتاج + قرار مالك على D-10 (تعمية الهوية 30 يومًا مقابل فواتير 7 سنوات) | أُغلق برمجيًا؛ التبقي مالك/بيئة |
| `R23-PRODUCT-COPY` | software-only · 1 جولة | `software_complete=true` (R92). `production_accepted=false`: D-14 (351/715 ملفًا بعربي صلب) عائق مُعلن | أُغلق برمجيًا؛ التبقي مالك |
| `P0-AUTHORITY` | software-only · 2-3 جولات | R93 + R94: الشروط الأربعة موثّقة بدليل. **لكن `requirements: INTEGRATION_ACCEPTANCE`** بمقتضى مثبت يحتاج جهازًا | **تصحيح تصنيف R88**: ليس software-only، بل mixed |

## 2. تصحيح تصنيف R88 — الأساس النصّي
`requirements: INTEGRATION_ACCEPTANCE` لا يظهر معرَّفًا في `docs/R23-execution/SOURCE-GATE.json`
(مفاتيحه: stage, production_ready, full_business_cycle_verified, real_devices_verified,
public_backend_verified, … — بلا قيمة `requirements`). معنى الوسم يُستنبط من كل استعمالاته
الفعلية في `ALL-TASKS-REMAINING.json`:

| البند الذي يحمل الوسم | نصّ «التحقق والقبول» الحرفي |
|---|---|
| `P0-NATIVE-ANDROID` | «ربط NDK وتشغيل الاختبار على محاكي **ثم جهاز فعلي**» |
| `P0-NATIVE-IOS` | «دمج أصلي وفحص على بيئة Apple **ثم جهاز فعلي**» |
| `P0-SYNC-RECOVERY` | «نجاح تأثير/حدث/إقرار معاً… لا API أعمال أو مجال مالي فعلي» |
| `P0-AUTHORITY` | «حفظ الحسابات والبيانات والصلاحيات والتراجع الآمن بلا قاعدة بديلة أو ترحيل صامت» |

الوسم في كل مثيل يقصد **قبولًا تكامليًا**، وفي حالتين صريحتان «ثم جهاز فعلي». وبندنا نفسه
يحمل في `legacy_snapshot.blockers`: «التسجيل الموحد وسلطة البيانات وإعداد الإنتاج **وقبول
الأجهزة/الأعمال مفتوحة بالدليل**». إذن: شرط الجهاز جزء من نصّ البند لا استنتاج خارجي.

## 3. الفرق بين الحالة الحالية والسقف
| | القيمة |
|---|---|
| الحالة الآن (بعد R94) | **preview 37 · production 87** |
| سقف قابل للبلوغ برمجيًا | **37 / 87 — وهو الحالة الحالية** |
| لو أُغلق `P0-AUTHORITY` برمجيًا | 36 / 86 — **غير متاح**: يحتاج `INTEGRATION_ACCEPTANCE` على جهاز |

الخلاصة: **نحن على السقف البرمجي.** لا بند من الـ37 يمكن إغلاقه بجولة كود إضافية.

## 4. توزيع الـ37 المتبقي (تصنيف R88 بعد التصحيح)
| التصنيف | العدد | أمثلة |
|---|---|---|
| device | 17 | `PCM-AUTH-01`, `PCM-AUTH-02`, `SMART-ID-P1…P4`, `R23-10`, `R23-11` |
| owner-data | 10 | `R23-02`, `R23-05`, `R23-13`, `R23-16`, `PCM-REL-03` |
| external | 4 | `R23-12` (شبكة/TLS/نطاق) |
| mixed | 8 → **9** (بعد ضمّ `P0-AUTHORITY`) | `PCM-QA-01`, `PCM-AST-02`, `PCM-REL-01/02`, `R23-03`, `PCM-SEC-01`, `R23-PRODUCT-COPY`, `P0-AUTHORITY` |
| software-only خالص | **3 → 2** | `PCM-SEC-01` و`R23-PRODUCT-COPY` — كلاهما `software_complete=true` أصلًا |

ملاحظة: `PCM-SEC-01` و`R23-PRODUCT-COPY` يظهران في «mixed» أيضًا لأن `production_accepted`
يحتاج مالكًا؛ التصنيف software-only يخصّ إمكانية إغلاق `software_complete`.

## 5. القرار المطلوب من المالك
لأي نزول إضافي في البوابات، لا يوجد مسار برمجي — المسار الوحيد **جلسة جهاز**:
1. `production_accepted` لـ`R23-03` → 87→86 (preview 37→36 إن انطبق حارس البند).
2. `production_accepted` لـ`PCM-SEC-01` + لقطة بيئة → 86→85.
3. `production_accepted` لـ`R23-PRODUCT-COPY` مع حلّ D-14 → 85→84.
4. `INTEGRATION_ACCEPTANCE` لـ`P0-AUTHORITY` على جهاز → 84→83.
الأثر المتوقع: **4–6 نقاط دفعة واحدة** مقابل صفر نقاط من أي جولة كود.
