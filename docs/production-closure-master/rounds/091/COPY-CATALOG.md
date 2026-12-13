# R91 — COPY-CATALOG (جرد وتصنيف كل نصّ مرئي)

**الفرع:** `fix/production-closure-round-074` · **خط الأساس:** `86262703fc8e0ad19fdd44f4b217196aadc21aaf` (R90)
**البند:** `LEGACY-R23-PRODUCT-COPY` · **الملفات الممسوحة:** 718 ملف Dart · **ملفات الشاشات:** 52

## 0. مسارات محصَّنة (Protected — تُفحص بـ`git diff` بعد كل التزام)

`app/lib/features/catalog/**` (120 ملفًا: أصناف، فئات، وحدات، أسعار، باركود، محرّك مخزون، شاشات إدارة الكتالوج)، `app/lib/core/localization/**` (المصطلحات)، `app/lib/features/account/**` (الإعدادات/التهيئة/الموصلات/الأجهزة/الصلاحيات/الفروع)، `app/lib/features/company/**`.

## 1. خلاصة الأرقام

| المؤشر | العدد |
|---|---|
| نصوص مرشّحة (ممسوحة) | 568 |
| قرار: حذف | 65 |
| قرار: حذف + تلميح داخل الحقل | 44 |
| قرار: إبقاء (خطأ/تحذير/زر/محصَّن) | 459 |
| تلميحات `hintText` موجودة | 41 |
| `InputDecoration` في المشروع | 287 |
| `helperText` (نصّ خارج الحقل أسفل الحقل) | 27 |

| الفئة | مرشّح | حذف | حذف+تلميح | إبقاء |
|---|---|---|---|---|
| أ | 155 | 29 | 0 | 126 |
| ب | 183 | 0 | 44 | 139 |
| ج | 36 | 0 | 0 | 36 |
| ج-كتالوج | 75 | 0 | 0 | 75 |
| أخرى | 119 | 36 | 0 | 83 |

## 2. جدول التصنيف الكامل

| # | الملف:سطر | الفئة | النصّ الحالي | القرار | النصّ الجديد / السبب |
|---|---|---|---|---|---|
| 1 | `app/lib/core/authorization/access_registry.dart:86` | أ | مراجع | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 2 | `app/lib/core/authorization/access_registry.dart:102` | أ | مراجع الاسترداد | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 3 | `app/lib/core/database/local_database_provenance.dart:5` | أخرى | تتطلب المراجعة وضع الصيانة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 4 | `app/lib/core/localization/app_strings.dart:34` | أخرى | يجب تغيير كلمة المرور الافتراضية قبل متابعة استخدام التطبيق. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 5 | `app/lib/core/localization/app_strings.dart:45` | أخرى | يجب أن تتكون كلمة المرور من 12 محرفاً على الأقل. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 6 | `app/lib/core/localization/app_strings.dart:91` | أخرى | اختر شركة لفتح مستكشف السوق | حذف | يُحذف · نص تعليمي زائد (خارج النطاق المصنَّف أ/ب) |
| 7 | `app/lib/core/localization/app_strings.dart:92` | أخرى | Select a company to open the marketplace explorer | حذف | يُحذف · نص تعليمي زائد (خارج النطاق المصنَّف أ/ب) |
| 8 | `app/lib/core/localization/app_strings.dart:142` | أخرى | اختر الشركة لعرض ملفها | حذف | يُحذف · نص تعليمي زائد (خارج النطاق المصنَّف أ/ب) |
| 9 | `app/lib/core/localization/app_strings.dart:143` | أخرى | Select a company to view its profile. | حذف | يُحذف · نص تعليمي زائد (خارج النطاق المصنَّف أ/ب) |
| 10 | `app/lib/core/localization/app_strings.dart:159` | أخرى | أنشئ أو اختر فئة أولاً | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 11 | `app/lib/core/localization/app_strings.dart:161` | أخرى | أدخل مبلغاً صالحاً بدقة العملة الوظيفية | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 12 | `app/lib/core/localization/app_strings.dart:171` | أخرى | لم يستوفِ السجل شروط العملية. راجع المتطلبات على الخادم. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 13 | `app/lib/core/localization/app_strings.dart:187` | أخرى | ميزان المراجعة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 14 | `app/lib/core/localization/app_strings.dart:224` | أخرى | أدخل معرف مستخدم الشركة؛ يتحقق الخادم من عضويته ويسجل التغيير بالتدقيق. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 15 | `app/lib/core/localization/app_strings.dart:251` | أخرى | يجب ألا يسبق تاريخ البداية تاريخ النهاية | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 16 | `app/lib/core/localization/app_strings.dart:281` | أخرى | اختر المستودع | حذف | يُحذف · نص تعليمي زائد (خارج النطاق المصنَّف أ/ب) |
| 17 | `app/lib/core/localization/app_strings.dart:417` | أخرى | اختر المورد | حذف | يُحذف · نص تعليمي زائد (خارج النطاق المصنَّف أ/ب) |
| 18 | `app/lib/core/localization/app_strings.dart:474` | أخرى | أدخل بريداً إلكترونياً صالحاً | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 19 | `app/lib/core/localization/app_strings.dart:476` | أخرى | كلمة المرور يجب أن تكون 8 أحرف على الأقل | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 20 | `app/lib/core/localization/app_strings.dart:478` | أخرى | لا يمكنك تعطيل حسابك | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 21 | `app/lib/core/localization/app_strings.dart:478` | أخرى | You cannot disable your own account | حذف | يُحذف · نص تعليمي زائد (خارج النطاق المصنَّف أ/ب) |
| 22 | `app/lib/core/localization/marketplace_strings.dart:27` | أ | تحقق من نطاق السعر؛ الحد الأدنى يجب ألا يتجاوز الأعلى. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 23 | `app/lib/core/localization/marketplace_strings.dart:41` | أ | أضف إلى السلة | إبقاء | — · نص زر/رابط قصير |
| 24 | `app/lib/core/localization/marketplace_strings.dart:63` | أ | تغير السعر أو التوفر؛ تم تحديث السلة، راجعها قبل إعادة الطلب. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 25 | `app/lib/core/localization/marketplace_strings.dart:77` | أ | اختر المتجر | إبقاء | — · نص زر/رابط قصير |
| 26 | `app/lib/core/localization/marketplace_strings.dart:77` | أ | Choose a store | إبقاء | — · نص زر/رابط قصير |
| 27 | `app/lib/core/localization/permission_strings.dart:21` | ج | أدخل البريد فقط. يجب أن يكون الحساب مسجلاً ونشطاً؛ يُسند دور customer تلقائياً. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 28 | `app/lib/core/localization/permission_strings.dart:41` | ج | You cannot manage members or roles in this company. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 29 | `app/lib/core/localization/permission_strings.dart:72` | ج | اختر شركة صراحةً لعرض أعضائها | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 30 | `app/lib/core/localization/permission_strings.dart:73` | ج | Select a company explicitly to view its members | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 31 | `app/lib/core/localization/permission_strings.dart:85` | ج | You cannot read members of this company. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 32 | `app/lib/core/localization/permission_strings.dart:175` | ج | إرسال مشتريات العميل للمراجعة دون صلاحية اعتمادها. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 33 | `app/lib/core/localization/permission_strings.dart:184` | ج | مراجعة واعتماد طلبات ائتمان العملاء. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 34 | `app/lib/core/printing/document_actions_panel.dart:108` | أخرى | تم تسليم الطلب للنظام؛ لم يتأكد الحفظ أو المشاركة. | حذف | يُحذف · نص تعليمي زائد (خارج النطاق المصنَّف أ/ب) |
| 35 | `app/lib/core/printing/document_actions_panel.dart:116` | أخرى | تعذرت العملية أو تغيرت الصلاحيات. للملفات الكبيرة استخدم PDF الكامل. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 36 | `app/lib/core/printing/document_preview_page.dart:101` | أخرى | المعاينة غير متاحة على هذا الجهاز؛ يمكنك حفظ ملف PDF الكامل. | حذف | يُحذف · نص تعليمي زائد (خارج النطاق المصنَّف أ/ب) |
| 37 | `app/lib/core/printing/record_print_projection.dart:209` | أخرى | غير متوازن — يحتاج مراجعة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 38 | `app/lib/core/sync/address_outbox_protocol.dart:83` | أخرى | حدّث العنوان وراجع آخر نسخة قبل تعديله | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 39 | `app/lib/core/widgets/account_sign_out_button.dart:49` | ب | Sign out did not complete. Please retry. | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 40 | `app/lib/core/widgets/awaited_metadata_dialog.dart:92` | أخرى | لم يُتحقق من اكتمال الحفظ. بقيت المدخلات هنا؛ راجع السجل الأصلي قبل إعادة الإرسال لتجنب التكرار. لم يُنشأ بديل محلي تلقائيًا. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 41 | `app/lib/core/widgets/awaited_metadata_dialog.dart:134` | أخرى | العودة للمراجعة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 42 | `app/lib/core/widgets/currency_selector.dart:40` | أخرى | اختر العملة | حذف | يُحذف · نص تعليمي زائد (خارج النطاق المصنَّف أ/ب) |
| 43 | `app/lib/core/widgets/currency_selector.dart:53` | أخرى | اختر عملة مسجلة ومتاحة لهذا الحساب. | حذف | يُحذف · نص تعليمي زائد (خارج النطاق المصنَّف أ/ب) |
| 44 | `app/lib/core/widgets/image_reference_field.dart:24` | أخرى | اختر صورة PNG أو JPEG أو WebP. | حذف | يُحذف · نص تعليمي زائد (خارج النطاق المصنَّف أ/ب) |
| 45 | `app/lib/core/widgets/image_reference_field.dart:37` | أخرى | أدخل رابط HTTPS صالحاً. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 46 | `app/lib/core/widgets/image_reference_field.dart:112` | أخرى | اختر صورة صالحة بحجم لا يتجاوز 4 ميجابايت. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 47 | `app/lib/core/widgets/image_reference_field.dart:113` | أخرى | تعذر رفع الصورة. راجع الاتصال وخدمة التخزين المعتمدة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 48 | `app/lib/core/widgets/image_reference_field.dart:171` | أخرى | رفع صور الشركة السحابية يحتاج خدمة تخزين معتمدة؛ استخدم الرابط. | حذف | يُحذف · نص تعليمي زائد (خارج النطاق المصنَّف أ/ب) |
| 49 | `app/lib/features/account/backup_action_buttons.dart:63` | ب | اكتملت استعادة SQLite والصور المحلية بعد التحقق والحفظ. المزامنة الخارجية تبقى معلقة للمراجعة؛ لم تُنقل بيانات الدخول أو هوية الجهاز. اضغط موافق للخروج من شاشة  | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 50 | `app/lib/features/account/company_admin_screen.dart:63` | ب | لا توجد شركات محفوظة على هذا الجهاز. أضف شركتك للبدء؛ لن تُنشأ بيانات تجريبية. | إبقاء | — · تحذير مالي/قانوني/أمني أو حالة — يبقى |
| 51 | `app/lib/features/account/company_archive_startup.dart:52` | ب | أدخل معرّف الشركة وبصمة SHA-256 وكلمة مرور الملف. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 52 | `app/lib/features/account/company_archive_startup.dart:100` | ب | أُدرجت السجلات محليًا لكن لم يتأكد الحفظ الدائم. أعد محاولة الحفظ. | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 53 | `app/lib/features/account/company_archive_startup.dart:120` | ب | لقاعدة فارغة فقط. يُستعاد نطاق الأرشيف المدعوم وتبقى المزامنة معلّقة للمراجعة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 54 | `app/lib/features/account/company_business_recovery_actions.dart:49` | ب | أدخل كلمة مرور الملف (12 حرفًا على الأقل). للاستيراد عند الإقلاع في قاعدة فارغة فقط، وضمن أنواع البيانات المدعومة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 55 | `app/lib/features/account/company_business_recovery_actions.dart:50` | ب | أدخل كلمة مرور الملف (12 حرفًا على الأقل). يعمل استرداد السجلات المفقودة على التثبيت نفسه فقط. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 56 | `app/lib/features/account/company_business_recovery_actions.dart:73` | ب | لم يُحفظ الملف: توجد مراجع أعمال مفقودة أو وسائط غير مضمنة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 57 | `app/lib/features/account/company_business_recovery_actions.dart:91` | ب | بعد اكتمال التنزيل، اختر الملف المحفوظ للتحقق منه. دون هذا التحقق لا يمكن استخدامه للاسترداد. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 58 | `app/lib/features/account/company_business_recovery_actions.dart:143` | ب | ستُعاد السجلات المفقودة فقط من الملف الموثّق. لا تُستبدل السجلات القائمة، وتلزم مراجعة الاستعادة بعد أي كتابة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 59 | `app/lib/features/account/company_business_recovery_actions.dart:177` | ب | استُرد $result سجلًا. راجع الاستعادة قبل استئناف المزامنة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 60 | `app/lib/features/account/company_create_dialog.dart:116` | ب | لم يُعتمد اكتمال الحفظ. المدخلات محفوظة في النافذة؛ راجع قائمة الشركات قبل إعادة الإنشاء لتجنب التكرار. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 61 | `app/lib/features/account/company_create_dialog.dart:128` | ب | أدخل اسمًا صحيحًا | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 62 | `app/lib/features/account/company_create_dialog.dart:186` | ب | أدخل الرمز صراحة؛ لا عملة مفترضة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 63 | `app/lib/features/account/company_create_dialog.dart:192` | ب | استخدم ثلاثة أحرف | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 64 | `app/lib/features/account/company_create_dialog.dart:204` | ب | العودة للمراجعة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 65 | `app/lib/features/account/company_policy_panel.dart:102` | ب | تعذر تحميل السياسة؛ راجع الصلاحية والاتصال. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 66 | `app/lib/features/account/company_policy_panel.dart:174` | ب | لم يعتمد الحفظ. راجع الصلاحية أو تغير النسخة أو قفل سنة مستخدمة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 67 | `app/lib/features/account/company_policy_panel.dart:206` | ب | الربط الحالي غير صالح للعملة أو الدور؛ راجعه صراحة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 68 | `app/lib/features/account/company_policy_panel.dart:272` | ب | اختر حسابات مصروفات تحليلية منفصلة غير مرتبطة بدور آخر. حسابات FX والأجور وغيرها لا تُستخدم لهذه الأغراض. اعتماد الربط لا يغيّر القيود التاريخية. | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 69 | `app/lib/features/account/company_profile_backup_actions.dart:114` | ب | استخدم من 12 إلى 256 حرفًا. | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 70 | `app/lib/features/account/currency_catalog_panel.dart:162` | ج-كتالوج | تعذر الحفظ. تحقق من عدم تكرار الرمز والصلاحيات واتصال الخادم عند الحاجة. بقيت المدخلات للمراجعة. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 71 | `app/lib/features/account/currency_catalog_panel.dart:195` | ج-كتالوج | أدخل 3 أحرف لاتينية. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 72 | `app/lib/features/account/currency_catalog_panel.dart:269` | ج-كتالوج | أدخل اسمًا بين حرفين و100 حرف دون محارف تحكم. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 73 | `app/lib/features/account/currency_catalog_repository.dart:201` | ج-كتالوج | أدخل رمزًا من 3 أحرف لاتينية واسمين ودقة بين 0 و4. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 74 | `app/lib/features/account/currency_settings_editor_actions.dart:51` | ج | احفظ أو راجع تعديلات المعدلات أولًا قبل تغيير العملة الوظيفية. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 75 | `app/lib/features/account/currency_settings_editor_actions.dart:90` | ج | تعذر اعتماد العملة. راجع الصلاحيات والفترة وسجل النشاط؛ بقيت المدخلات للمراجعة. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 76 | `app/lib/features/account/currency_settings_editor_actions.dart:108` | ج | أدخل معدلًا موجبًا صحيحًا حتى 6 منازل عشرية. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 77 | `app/lib/features/account/currency_settings_editor_actions.dart:143` | ج | تعذر اعتماد المعدل. راجع السياق والصلاحيات والسعر؛ لا تُعتبر العملية مؤكدة. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 78 | `app/lib/features/account/currency_settings_models.dart:40` | ج | أدخل رقمًا موجبًا لا يتجاوز 6 منازل عشرية | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 79 | `app/lib/features/account/currency_settings_models.dart:47` | ج | المعدل يجب أن يكون أكبر من صفر | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 80 | `app/lib/features/account/currency_settings_screen.dart:90` | ج | اختر الشركة أولاً | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 81 | `app/lib/features/account/currency_settings_screen.dart:136` | ج | استُبعدت ${snapshot.excludedRateScopes} معدلات بلا أساس عملة مطابق وموثق. السجلات الأصلية محفوظة للمراجعة؛ لا يُفترض سعر بديل. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 82 | `app/lib/features/account/currency_settings_screen.dart:210` | ج | اختر العملة الوظيفية أولًا لعرض أسعار الصرف. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 83 | `app/lib/features/account/device_pairing_panel.dart:237` | ج | تعذر تأكيد العملية. إذا انقطع الرد، اطلب من المسؤول مراجعة الجهاز قبل إنشاء دعوة جديدة. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 84 | `app/lib/features/account/foreign_cash_panel.dart:174` | ب | اختر حساب مصروف تحليلياً مخصصاً لهذا الصرف، لا حساب مخزون أو مورد أو فروق. | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 85 | `app/lib/features/account/foreign_cash_panel.dart:176` | ب | تعذر حفظ سند النقد. راجع الحساب والعملات والسعر المعتمد والمرجع والصلاحيات. [$code] | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 86 | `app/lib/features/account/local_data_backup_service.dart:171` | ب | استخدم كلمة مرور من 12 إلى 256 حرفًا | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 87 | `app/lib/features/account/local_data_management_actions.dart:55` | ب | تعذر إكمال العملية. راجع حالة البيانات والملف؛ المزامنة تبقى معلقة إذا تم اعتماد الاستعادة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 88 | `app/lib/features/account/local_data_management_actions.dart:314` | ب | تغيرت البيانات أثناء مراجعة النسخة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 89 | `app/lib/features/account/local_data_management_actions.dart:353` | ب | هذا ليس حذفاً انتقائياً للتجربة. سيحذف الطلبات والقيود والمنتجات المحلية كلها. تابع فقط بعد التأكد أن ملف النسخة محفوظ خارج التطبيق وأن مساحة العمل تجريبية بالك | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 90 | `app/lib/features/account/local_data_management_actions.dart:370` | ب | تم تصفير مساحة العمل بإقرار المالك دون معاملات تجريبية. المزامنة الخارجية معلقة للمراجعة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 91 | `app/lib/features/account/local_data_management_actions.dart:391` | ب | مراجعة آثار تجربة سابقة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 92 | `app/lib/features/account/local_data_management_actions.dart:396` | ب | مراجع مشتبه بها تحتاج مراجعة: ${report[ | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 93 | `app/lib/features/account/local_data_management_widgets.dart:94` | ب | تصدير الشركة لقاعدة جديدة يتحقق من المراجع المدعومة قبل الحفظ. لا يحل محل النسخة الشاملة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 94 | `app/lib/features/account/local_data_management_widgets.dart:126` | ب | لا ترسل بيانات تجربة مستعادة إلى خادم حقيقي. يلزم مراجعة الربط وهوية مساحة العمل قبل إعادة الاتصال. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 95 | `app/lib/features/account/local_data_management_widgets.dart:133` | ب | مراجعة حظر المزامنة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 96 | `app/lib/features/account/local_data_management_widgets.dart:138` | ب | مراجعة آثار تجربة سابقة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 97 | `app/lib/features/account/local_data_restore_review_actions.dart:19` | ب | مراجعة حظر المزامنة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 98 | `app/lib/features/account/local_data_restore_review_actions.dart:26` | ب | هذه مراجعة محلية فقط؛ لا تتصل بالخادم ولا ترسل بيانات. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 99 | `app/lib/features/account/local_fiscal_review_panel.dart:96` | ب | ستُرحّل نتيجة السنة وتُقفل فترتها ويُحفظ مستند افتتاح دون تكرار الأرصدة في الدفتر. لا تتجاوز هذه العملية موانع المراجعة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 100 | `app/lib/features/account/local_fiscal_review_panel.dart:135` | ب | تعذر الإقفال؛ راجع موانع الفترة والحسابات: $e | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 101 | `app/lib/features/account/local_fiscal_review_panel.dart:173` | ب | السنة المالية — المراجعة والإقفال المحلي | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 102 | `app/lib/features/account/local_fiscal_review_panel.dart:178` | ب | لا تنشئ هذه المراجعة قيوداً افتتاحية أو ختامية، ولا تفك قفل | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 103 | `app/lib/features/account/local_fiscal_review_panel.dart:209` | ب | تعذر إكمال المراجعة: $_error | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 104 | `app/lib/features/account/local_operation_review_actions.dart:20` | ب | مراجعة العمليات غير المؤكدة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 105 | `app/lib/features/account/local_operation_review_actions.dart:39` | ب | قديم — مراجعة يدوية | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 106 | `app/lib/features/account/local_operation_review_actions.dart:43` | ب | تسجيل مراجعة / تعافٍ | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 107 | `app/lib/features/account/local_operation_review_actions.dart:84` | ب | توثيق قرار المراجعة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 108 | `app/lib/features/account/local_operation_review_actions.dart:97` | ب | سبب المراجعة والدليل المتاح | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 109 | `app/lib/features/account/local_operation_review_actions.dart:99` | ب | دوّن ما راجعته؛ الملاحظة ليست إثبات دفع أو إقرار خادم | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 110 | `app/lib/features/account/local_operation_review_actions.dart:152` | ب | لم يعتمد القرار. تحقق من الصلاحيات والملاحظة وحالة العملية؛ البيانات الأصلية باقية. | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 111 | `app/lib/features/account/local_server_package_panel.dart:87` | ب | المزامنة التلقائية تخص العمليات المؤهلة في الطابور الحالي عند السماح بالشبكة. عند انقطاع الاتصال تبقى التغييرات محلية؛ تُراجع التعارضات ولا تُحذف لحلها تلقائياً | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 112 | `app/lib/features/account/local_user_editor.dart:230` | ب | لم يُعتمد الحفظ؛ راجع الصلاحيات والسياق والبيانات. بقيت المدخلات دون إغلاق. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 113 | `app/lib/features/account/local_user_management_screen.dart:218` | ب | You cannot manage users for this company. | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 114 | `app/lib/features/account/local_user_management_screen.dart:220` | ب | لا يمكنك تعطيل حسابك. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 115 | `app/lib/features/account/local_user_management_screen.dart:221` | ب | You cannot disable your own account. | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 116 | `app/lib/features/account/local_user_management_screen.dart:232` | ب | كلمة المرور يجب أن تكون 8 أحرف على الأقل. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 117 | `app/lib/features/account/local_user_management_screen.dart:352` | ب | تنبيه: هؤلاء المستخدمون محليون لهذا الجهاز فقط. لا يملك المستخدم حساباً سحابياً تلقائياً ولا تتم مزامنة هذه البيانات. | إبقاء | — · تحذير مالي/قانوني/أمني أو حالة — يبقى |
| 118 | `app/lib/features/account/native_account_key_dialog.dart:73` | ب | لم تتأكد النتيجة. أعد التحقق من المالك ومراجعة الحالة الحالية؛ لا تعِد إرسال إيصال قديم. بقي الحجر قائماً. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 119 | `app/lib/features/account/native_account_key_dialog.dart:94` | ب | مراجعة مفاتيح المحاسبة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 120 | `app/lib/features/account/native_account_key_dialog.dart:105` | ب | اختر الحساب والمفتاح صراحةً. الفحصان التقنيان والمعاينة لا يمثلان موافقة بشرية. يلزم تأكيد واحد منك بعد عرض الفروق. لا أرصدة أو معاملات أو صلاحيات جديدة، ولا رف | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 121 | `app/lib/features/account/native_account_key_dialog.dart:112` | ب | انتهت المراجعة أو تغير السياق. أغلق وأعد التحقق. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 122 | `app/lib/features/account/native_company_policy_dialog.dart:66` | ب | مراجعة تعيينات التكلفة الأصلية | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 123 | `app/lib/features/account/native_company_policy_dialog.dart:70` | ب | مراجعة السياسة في المصدر | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 124 | `app/lib/features/account/native_company_policy_dialog.dart:128` | ب | لم تتأكد النتيجة. راجع المصدر والمالك والحالة الحالية. لا إعادة تلقائية لموافقة قديمة، والحجر قائم. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 125 | `app/lib/features/account/native_company_policy_dialog.dart:148` | ب | مراجعة سياسة الشركة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 126 | `app/lib/features/account/native_company_policy_dialog.dart:158` | ب | تُنقل السنة المالية وتعيينات الحسابات واعتماداتها الأصلية كما هي، دون إنشاء أرصدة أو قيود أو تغيير صلاحيات. المراجعتان التقنيتان والمعاينة ليست موافقة بشرية. يل | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 127 | `app/lib/features/account/native_company_policy_dialog.dart:165` | ب | مراجعة الخادم الحالية: ${_preview!.targetRevision}؛ لا تستبدل بمراجعة المصدر. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 128 | `app/lib/features/account/native_company_policy_dialog.dart:187` | ب | تغيّر المصدر أو النطاق أو انتهت المراجعة. أغلق وأعد التحقق. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 129 | `app/lib/features/account/native_company_settings_dialog.dart:70` | ج | لم تتأكد النتيجة. راجع المصدر والمالك والحالة الحالية؛ لا إعادة تلقائية لموافقة قديمة. الحجر قائم. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 130 | `app/lib/features/account/native_company_settings_dialog.dart:99` | ج | مراجعة ملف الشركة | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 131 | `app/lib/features/account/native_company_settings_dialog.dart:101` | ج | مراجعة التاريخ الضريبي الأصلي | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 132 | `app/lib/features/account/native_company_settings_dialog.dart:115` | ج | تُراجع أسماء الشركة والعنوان والمدينة والدولة كما في المصدر. لا تغيير لاسم التطبيق أو بيانات المالك. مراجع الصور محفوظة فقط؛ نقل الملفات وقبولها في البند الثالث | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 133 | `app/lib/features/account/native_company_settings_dialog.dart:133` | ج | مرجع الصورة مختلف: محفوظ للمراجعة اللاحقة، ولم يُنشر أو يُستبدل في الخادم. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 134 | `app/lib/features/account/native_company_settings_dialog.dart:162` | ج | انتهت المراجعة أو تغير المصدر أو النطاق. أغلق وأعد التحقق. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 135 | `app/lib/features/account/native_definition_mapping_fields.dart:50` | ب | تحتاج تعريفات مراكز التكلفة إلى مراجعة قبل النقل. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 136 | `app/lib/features/account/native_definition_mapping_fields.dart:104` | ب | Codes do not change original IDs. Choose an inventory account for each unbound warehouse. No balances or journals are created. | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 137 | `app/lib/features/account/native_identity_import_action.dart:100` | ب | مراجعة صلاحيات الشركات الأصلية | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 138 | `app/lib/features/account/native_identity_import_action.dart:134` | ب | تغير النطاق أو انتهت المراجعة. أعد التحقق. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 139 | `app/lib/features/account/native_identity_import_action.dart:169` | ب | مراجعة سياسة الشركة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 140 | `app/lib/features/account/native_identity_import_action.dart:179` | ب | مراجعة مفاتيح المحاسبة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 141 | `app/lib/features/account/native_identity_import_action.dart:190` | ب | مراجعة تحديث تعريفات موجودة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 142 | `app/lib/features/account/native_identity_import_action.dart:322` | ب | تأكد حفظ صلاحيات الشركات المطابقة للمصدر. لا تفعيل للأعمال أو رفع للحجر، ولا تغيير في حسابات التطبيق المحلية. | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 143 | `app/lib/features/account/native_identity_import_action.dart:327` | ب | تأكد نقل تعريفات المساحة؛ الأرصدة والأعمال والصلاحيات لم تُفعّل والحجر قائم. | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 144 | `app/lib/features/account/native_identity_import_action.dart:331` | ب | تأكد نقل تعريفات الحسابات إلى المشغّل المحلي. الصلاحيات والأعمال ما زالت محجورة ولم تتغير بيانات التطبيق. | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 145 | `app/lib/features/account/native_identity_import_action.dart:340` | ب | لم تتأكد نتيجة نقل التعريفات. أعد التحقق والمراجعة بنفس البيانات؛ لا تغيّر الهويات لإعادة المحاولة. بقي الحجر قائماً. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 146 | `app/lib/features/account/native_identity_import_action.dart:454` | ب | مراجعة صلاحيات الشركات | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 147 | `app/lib/features/account/native_identity_import_action.dart:456` | ب | مراجعة نقل تعريفات المساحة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 148 | `app/lib/features/account/native_permission_reconcile_dialog.dart:110` | ج | لم تتأكد المصالحة. أعد التحقق من المالك وراجع الحالة مجدداً؛ لم يُرفع الحجر. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 149 | `app/lib/features/account/native_permission_reconcile_dialog.dart:162` | ج | تطبيق مجموعة الصلاحيات الحالية من المصدر بمراجعة الفروق | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 150 | `app/lib/features/account/native_permission_reconcile_dialog.dart:188` | ج | راجعت جميع الفروق المعروضة وأوافق على تطبيقها فقط | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 151 | `app/lib/features/account/native_permission_reconcile_dialog.dart:230` | ج | مجموعات ستتغير: ${_preview!.restoredScopes}. راجع الإضافة والسحب أدناه. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 152 | `app/lib/features/account/native_permission_reconcile_dialog.dart:268` | ج | انتهت مراجعة المالك. أعد التحقق. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 153 | `app/lib/features/account/native_permission_reconcile_dialog.dart:316` | ج | أوافق على تحديث التعريفات المراجعة | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 154 | `app/lib/features/account/network_settings_editor_actions.dart:60` | ج | تغيرت الإعدادات من مسار آخر؛ راجع القيم المحفوظة قبل إعادة فتح المحرر. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 155 | `app/lib/features/account/network_settings_editor_actions.dart:72` | ج | تغير السياق بعد بدء الحفظ؛ أعد فتح الإعدادات وراجع القيم الفعلية. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 156 | `app/lib/features/account/network_settings_editor_actions.dart:90` | ج | تعذر اعتماد الإعدادات؛ لم تُعرض كإعدادات مطبقة. راجع العناوين والتخزين والسياق. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 157 | `app/lib/features/account/network_settings_screen.dart:352` | ج | عنوان احتياطي صالح؛ راجع العنوان المستخدم فعلياً أعلاه. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 158 | `app/lib/features/account/owner_handoff_panel.dart:78` | ب | البيانات والنسخ الاحتياطي ومراجعة العمليات | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 159 | `app/lib/features/account/owner_handoff_panel.dart:100` | ب | لا توجد أسماء شركات أو مزود دفع مفروضة هنا. راجع الإعدادات الفعلية قبل التفعيل. هذه القائمة إرشاد وليست شهادة جاهزية إنتاج. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 160 | `app/lib/features/account/owner_handoff_panel.dart:114` | ب | مراجعة الاستعادة مطلوبة؛ لا تزيلها هذه القائمة ولا تتيح الاتصال المحظور. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 161 | `app/lib/features/account/release_icon_bundle.dart:18` | ب | Select an icon file from the device | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 162 | `app/lib/features/account/release_icon_panel.dart:55` | ب | حُفظت أصول الأيقونة للمراجعة والبناء؛ لم يتغير التطبيق المثبّت. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 163 | `app/lib/features/account/release_icon_panel.dart:65` | ب | اختر صورة مربعة من الجهاز، من 512 إلى 4096 بكسل، ثم أعد التصدير. | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 164 | `app/lib/features/account/sales_tax_rule_dialog.dart:54` | ب | لا نسبة افتراضية. الاعتماد خطوة منفصلة؛ عند تغيير النسبة أضف نسخة مؤرخة من الرمز نفسه، ولا تعدّل الفاتورة الأصلية. | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 165 | `app/lib/features/account/sales_tax_rule_dialog.dart:124` | ب | أدخل نسبة من 0 إلى 100 بلا تقريب | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 166 | `app/lib/features/account/sales_tax_rule_dialog.dart:153` | ب | اختر حساباً قائماً؛ لا ينشأ حساب مكرر | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 167 | `app/lib/features/account/sales_tax_rule_dialog.dart:197` | ب | أدخل نصًا من 2 إلى 120 حرفًا | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 168 | `app/lib/features/account/tax_policy_actions.dart:77` | ب | تعذر تحميل الحسابات أو التحقق من حفظ المسودة؛ راجع المصدر. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 169 | `app/lib/features/account/tax_policy_screen.dart:61` | ب | اختر شركة أولاً | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 170 | `app/lib/features/account/tax_policy_screen.dart:132` | ب | لم يُعتمد الإجراء. راجع الصلاحيات وتاريخ السريان وحساب الضريبة وعدم تعارض القواعد، ثم أعد التحميل قبل المحاولة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 171 | `app/lib/features/account/tax_policy_screen.dart:149` | ب | تغير سياق الجلسة أو الشركة أو الاتصال؛ أعد تحميل الشاشة للمراجعة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 172 | `app/lib/features/account/tax_policy_screen.dart:306` | ب | مراجعة واعتماد | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 173 | `app/lib/features/account/tax_policy_screen.dart:311` | ب | المراجعة: تفاصيل الضرائب محفوظة مع الفواتير، والخصومات والمرتجعات تعتمد لقطة الفاتورة الأصلية. تقارير الدفتر لا تعادل إقراراً ضريبياً قانونياً، وتطبق الشركات ال | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 174 | `app/lib/features/account/workspace_scope_review_panel.dart:139` | ب | تغير النطاق أو انتهت المراجعة. أعد التحقق قبل المتابعة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 175 | `app/lib/features/account/workspace_scope_review_panel.dart:188` | ب | تعذر اعتماد المطابقة. تحقق من بيانات المالك وصلاحيات حساب الخادم والاتصال ثم أعد المراجعة. لم تُنقل البيانات. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 176 | `app/lib/features/account/workspace_scope_review_panel.dart:264` | ب | اختر الشركة والمستودع المحليين في التطبيق، ثم تحقق من مالك المساحة وحساب الخادم المخوّل. تطابق الأسماء أو الأرقام لا يثبت الملكية. | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 177 | `app/lib/features/account/workspace_scope_review_panel.dart:303` | ب | مراجعة المطابقة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 178 | `app/lib/features/accounting/account_currency_dialog.dart:135` | ب | تعذر الإضافة. راجع الصلاحيات والعملة المسجلة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 179 | `app/lib/features/accounting/bank_accounts_dialogs.dart:270` | ب | تأكد من دعم حساب الأستاذ للعملة وعدم ارتباطها بطريقة دفع منشورة. | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 180 | `app/lib/features/accounting/bank_accounts_profile.dart:55` | ب | تعذر حفظ بيانات الوجهة. أعد تحميلها وراجع الصلاحيات والاتصال. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 181 | `app/lib/features/accounting/bank_accounts_strings.dart:14` | ب | لا توجد حسابات بنكية؛ أضف أول حساب لإعداد دفتر الأستاذ. | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 182 | `app/lib/features/accounting/bank_accounts_strings.dart:20` | ب | لا توجد محافظ؛ أضف أول محفظة مرتبطة بدفتر الأستاذ. | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 183 | `app/lib/features/accounting/chart_of_accounts_dialog.dart:71` | ب | اختر الحساب الأب | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 184 | `app/lib/features/accounting/chart_of_accounts_dialog.dart:194` | ب | اختر عملة واحدة على الأقل؛ يمكنك إضافة المزيد لاحقًا. | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 185 | `app/lib/features/accounting/chart_of_accounts_screen.dart:22` | ب | اختر الشركة أولًا | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 186 | `app/lib/features/accounting/chart_of_accounts_screen.dart:81` | ب | أُنشئ الحساب؛ لم يكتمل ربط العملات. راجع عملات الحساب نفسه ولا تُنشئ نسخة أخرى. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 187 | `app/lib/features/accounting/chart_of_accounts_screen.dart:99` | ب | الحساب محفوظ؛ راجع العملات. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 188 | `app/lib/features/accounting/chart_of_accounts_screen.dart:109` | ب | تعذر إكمال إنشاء الحساب؛ راجع القائمة قبل إعادة المحاولة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 189 | `app/lib/features/accounting/chart_of_accounts_screen.dart:159` | ب | · اضغط لإدارة العملات | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 190 | `app/lib/features/accounting/chart_of_accounts_screen.dart:205` | ب | تعذر تحميل عملات الحساب. راجع الصلاحيات والاتصال. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 191 | `app/lib/features/accounting/customer_collections_strings.dart:37` | ب | لا توجد حسابات بنكية نشطة؛ أضف حساباً أو اختر النقد. | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 192 | `app/lib/features/accounting/customer_collections_strings.dart:42` | ب | أدخل مبلغاً صحيحاً ضمن الرصيد المتبقي | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 193 | `app/lib/features/accounting/journal_entries_screen.dart:62` | ب | اختر شركة أولاً | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 194 | `app/lib/features/accounting/journal_entries_screen.dart:119` | ب | غير متوازن — راجع القيود | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 195 | `app/lib/features/accounting/local_journal.dart:189` | ب | مبلغ التحصيل يجب أن يكون أكبر من صفر | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 196 | `app/lib/features/accounting/local_journal.dart:270` | ب | إجمالي الأقساط يجب أن يكون أكبر من صفر | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 197 | `app/lib/features/accounting/local_journal.dart:271` | ب | عدد الأقساط يجب أن يكون أكبر من صفر | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 198 | `app/lib/features/accounting/manual_sales_screen.dart:354` | ب | أدخل القيمة بوحدات العملة الصغرى | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 199 | `app/lib/features/accounting/manual_sales_screen.dart:383` | ب | اختر الشركة والمخزن والعميل أولاً. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 200 | `app/lib/features/accounting/manual_sales_screen.dart:451` | ب | تعذر إرسال الفاتورة؛ راجع الصلاحية أو بيانات الطلب ثم أعد المحاولة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 201 | `app/lib/features/accounting/payment_account_dialog.dart:108` | ب | اختر الحساب التحليلي | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 202 | `app/lib/features/accounting/payment_account_dialog.dart:129` | ب | اختر حساباً تحليلياً من الدليل. | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 203 | `app/lib/features/accounting/payment_account_dialog.dart:202` | ب | أدخل $label | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 204 | `app/lib/features/accounting/payment_account_dialog.dart:209` | ب | أدخل آخر أربعة أرقام. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 205 | `app/lib/features/accounting/payment_account_dialog.dart:237` | ب | راجع العملات | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 206 | `app/lib/features/accounting/payment_account_dialog.dart:239` | ب | اختر عملة واحدة على الأقل من عملات حساب الأستاذ. | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 207 | `app/lib/features/accounting/receipt_voucher_dialog.dart:255` | ب | اختر عملة مسجلة أولاً | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 208 | `app/lib/features/accounting/receipt_voucher_dialog.dart:259` | ب | أدخل المبلغ | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 209 | `app/lib/features/accounting/receipt_voucher_dialog.dart:272` | ب | اختر حسابًا مقابلًا نشطًا يدعم عملة السند. | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 210 | `app/lib/features/accounting/receipt_voucher_dialog.dart:276` | ب | المبلغ يجب أن يكون أكبر من صفر | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 211 | `app/lib/features/accounting/receipt_voucher_screen.dart:76` | ب | اختر شركة أولاً | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 212 | `app/lib/features/auth/account_biometric_toggle.dart:50` | ب | كلمة المرور هي طريقة الدخول الافتراضية. يمكنك إضافة البصمة. | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 213 | `app/lib/features/auth/device_identity_controls.dart:38` | ج | اختر حسابك | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 214 | `app/lib/features/auth/device_identity_controls.dart:105` | ج | استخدم كلمة المرور | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 215 | `app/lib/features/auth/device_session_choice.dart:18` | ج | تذكّر الحساب على جهازك الشخصي، أو اختر جلسة مؤقتة على جهاز مشترك. بيانات حسابك محفوظة في الحالتين. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 216 | `app/lib/features/auth/sign_in_screen.dart:417` | أ | استخدم البصمة | إبقاء | — · نص زر/رابط قصير |
| 217 | `app/lib/features/auth/sign_in_screen.dart:419` | أ | اختر حسابك بالبصمة | إبقاء | — · نص زر/رابط قصير |
| 218 | `app/lib/features/cart/cart_checkout_panel.dart:157` | أ | اختر منطقة الخدمة | إبقاء | — · نص زر/رابط قصير |
| 219 | `app/lib/features/cart/cart_checkout_panel.dart:182` | أ | لا فئات توصيل معتمدة بعملة الطلب؛ أضفها من إدارة الشحن. | حذف | يُحذف · نص تعليمي زائد خارج الحقول (فئة أ) |
| 220 | `app/lib/features/cart/cart_checkout_panel.dart:255` | أ | أدخل الكود إن وجد | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 221 | `app/lib/features/cart/cart_checkout_panel.dart:267` | أ | اختر النطاق | إبقاء | — · نص زر/رابط قصير |
| 222 | `app/lib/features/cart/cart_checkout_panel.dart:275` | أ | الإجمالي المعروض مبدئي قبل خصم/ضريبة الخادم. ستراجع المبلغ النهائي وفئة التوصيل قبل إرسال الطلب. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 223 | `app/lib/features/cart/cart_checkout_review.dart:9` | أ | الدفع بعملة مختلفة يتطلب سعر صرف معتمدًا وتسوية محاسبية. اختر عملة الطلب للمتابعة. | حذف | يُحذف · نص تعليمي زائد خارج الحقول (فئة أ) |
| 224 | `app/lib/features/cart/cart_checkout_review.dart:27` | أ | أدخل رقم جوال أو بريداً إلكترونياً صالحاً. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 225 | `app/lib/features/cart/cart_checkout_review.dart:33` | أ | أدخل عنوان تسليم واضحاً (خمسة أحرف على الأقل). | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 226 | `app/lib/features/cart/cart_checkout_review.dart:42` | أ | اختر البنك أو المحفظة وأدخل رقم العملية الصحيح. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 227 | `app/lib/features/cart/cart_checkout_review.dart:50` | أ | اختر الشركة والمستودع أولاً. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 228 | `app/lib/features/cart/cart_checkout_review.dart:71` | أ | اختر عنوان التوصيل. | إبقاء | — · نص زر/رابط قصير |
| 229 | `app/lib/features/cart/cart_checkout_review.dart:142` | أ | الطلب محفوظ محلياً ولم يُؤكد من الخادم بعد. راجع حالة المزامنة قبل إنشاء طلب آخر. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 230 | `app/lib/features/cart/cart_checkout_review.dart:169` | أ | توجد عملية سلة أو طلب غير مؤكدة. راجع الطلبات والمزامنة قبل إعادة الإرسال؛ لن تُنشأ نسخة أخرى تلقائياً. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 231 | `app/lib/features/cart/cart_checkout_review.dart:171` | أ | يلزم تحديث السلة من النسخة المتوافقة أو مراجعة العملية القديمة؛ لم تُحذف بياناتك. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 232 | `app/lib/features/cart/cart_checkout_review.dart:175` | أ | تغير السعر أو الضريبة أو فئة التوصيل. حدّث السلة وراجع العرض الجديد؛ لا ترسل نسخة أخرى من عملية غير مؤكدة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 233 | `app/lib/features/cart/cart_checkout_review.dart:176` | أ | تغيرت فئة التوصيل أو عملتها. راجع التسعيرة المعتمدة قبل إعادة الإرسال. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 234 | `app/lib/features/cart/cart_checkout_review.dart:177` | أ | تغيرت السلة أو سياسة الضريبة. راجع الإجمالي الموثق مرة أخرى؛ لم يُنشأ طلب جديد. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 235 | `app/lib/features/cart/cart_checkout_review.dart:187` | أ | تغير سعر أو عملة أحد المنتجات. أعد اختياره وراجع الإجمالي. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 236 | `app/lib/features/cart/cart_checkout_review.dart:189` | أ | اختر منطقة عنوان ضمن مناطق الخدمة المعتمدة للفئة. | حذف | يُحذف · نص تعليمي زائد خارج الحقول (فئة أ) |
| 237 | `app/lib/features/cart/cart_checkout_review.dart:191` | أ | أدخل حساب المرسل وفق متطلبات الشركة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 238 | `app/lib/features/cart/cart_checkout_review.dart:193` | أ | اختر صورة إشعار صحيحة وفق متطلبات الشركة. | حذف | يُحذف · نص تعليمي زائد خارج الحقول (فئة أ) |
| 239 | `app/lib/features/cart/cart_checkout_review.dart:194` | أ | رقم العملية مستخدم بالفعل لهذه الطريقة. راجع طلباتك قبل إعادة الإرسال. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 240 | `app/lib/features/cart/cart_checkout_review.dart:201` | أ | طريقة الدفع غير متاحة حالياً. حدّث القائمة واختر طريقة معتمدة. | حذف | يُحذف · نص تعليمي زائد خارج الحقول (فئة أ) |
| 241 | `app/lib/features/cart/cart_checkout_review.dart:202` | أ | التحويل في مساحة مرتبطة بالخادم يتطلب إصدار الفاتورة ومراجعتها عبر الخادم. بياناتك لم تُرسل. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 242 | `app/lib/features/cart/cart_checkout_review.dart:214` | أ | راجع البيانات | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 243 | `app/lib/features/cart/cart_checkout_review.dart:269` | أ | راجع إجمالي الخادم قبل إنشاء الطلب | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 244 | `app/lib/features/cart/cart_checkout_review.dart:295` | أ | التوصيل بند خدمة داخل الإجمالي وليس إضافة ثانية. إذا تغير السعر أو الضريبة قبل الحفظ سيُطلب منك مراجعة جديدة؛ تأكيد الطلب ليس إثبات سداد. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 245 | `app/lib/features/cart/cart_local_tax_review.dart:28` | أ | مراجعة المبلغ النهائي المحلي | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 246 | `app/lib/features/cart/checkout_delivery_picker.dart:36` | أ | اختر فئة التوصيل | إبقاء | — · نص زر/رابط قصير |
| 247 | `app/lib/features/cart/checkout_identity_fields.dart:108` | أ | توجد بيانات متعددة محفوظة؛ أدخل الاسم المناسب للطلب | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 248 | `app/lib/features/cart/checkout_payment_fields.dart:106` | أ | لا توجد طريقة دفع منشورة بعملة الطلب لهذا النوع. يمكنك اختيار الدفع عند الاستلام. | حذف | يُحذف · نص تعليمي زائد خارج الحقول (فئة أ) |
| 249 | `app/lib/features/cart/checkout_payment_fields.dart:123` | أ | اختر من الطرق المعتمدة | حذف | يُحذف · نص تعليمي زائد خارج الحقول (فئة أ) |
| 250 | `app/lib/features/cart/checkout_payment_fields.dart:199` | أ | تعذر فتح التطبيق. يمكنك اتباع تعليمات التحويل اليدوي. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 251 | `app/lib/features/cart/checkout_payment_fields.dart:224` | أ | أدخل المرجع الظاهر في إيصال البنك أو المحفظة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 252 | `app/lib/features/cart/checkout_payment_fields.dart:231` | أ | يُرسل المرجع للمراجعة ولا يثبت التحويل. لا تُعتمد العملية إلا بعد تحقق مسؤول مخوّل من وصول المبلغ إلى حساب الشركة؛ صورة الإشعار أو QR وحدهما لا يكفيان. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 253 | `app/lib/features/cart/checkout_saved_address_picker.dart:46` | أ | لا توجد عناوين محفوظة لهذه الشركة. أدخل عنوان التسليم أدناه أو أضفه من حسابي. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 254 | `app/lib/features/cart/checkout_saved_address_picker.dart:47` | أ | No saved addresses for this company. Enter the delivery address below or add one in Account. | حذف | يُحذف · نص تعليمي زائد خارج الحقول (فئة أ) |
| 255 | `app/lib/features/cart/checkout_saved_address_picker.dart:74` | أ | اختر عنوانًا محفوظًا | إبقاء | — · نص زر/رابط قصير |
| 256 | `app/lib/features/cart/checkout_saved_address_picker.dart:74` | أ | Choose a saved address | حذف | يُحذف · نص تعليمي زائد خارج الحقول (فئة أ) |
| 257 | `app/lib/features/cart/commerce_address_commands.dart:21` | أ | للعنوان عملية غير مؤكدة؛ انتظر المزامنة أو راجع التعارض قبل تعديله أو استخدامه | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 258 | `app/lib/features/cart/commerce_checkout_remote.dart:77` | أ | راجع السلة غير الفارغة قبل إنشاء الطلب | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 259 | `app/lib/features/cart/delivery_policy.dart:141` | أ | شركة شحن · تُحدَّد بعد المراجعة (حتى $courierBeyondKm كم) | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 260 | `app/lib/features/cart/delivery_policy.dart:163` | أ | شركة شحن · تُحدَّد بعد المراجعة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 261 | `app/lib/features/catalog/amazon/catalog_editor_screen.dart:127` | ج-كتالوج | أكمل الحقول المطلوبة قبل الحفظ | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 262 | `app/lib/features/catalog/amazon/catalog_editor_screen.dart:294` | ج-كتالوج | أضف صورة الغلاف أولًا | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 263 | `app/lib/features/catalog/amazon/catalog_models.dart:295` | ج-كتالوج | السعر يجب أن يكون أكبر من صفر | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 264 | `app/lib/features/catalog/amazon/catalog_models.dart:303` | ج-كتالوج | الوزن يجب أن يكون أكبر من صفر | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 265 | `app/lib/features/catalog/amazon/catalog_models.dart:308` | ج-كتالوج | أضف صورة واحدة على الأقل للألبوم | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 266 | `app/lib/features/catalog/amazon/catalog_models.dart:317` | ج-كتالوج | اختر صورة الغلاف | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 267 | `app/lib/features/catalog/amazon/catalog_models.dart:331` | ج-كتالوج | أضف وصفًا للصورة (يُحسّن الظهور في البحث) | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 268 | `app/lib/features/catalog/amazon/catalog_models.dart:354` | ج-كتالوج | أضف وصفًا أطول قبل النشر (تحسين محركات البحث) | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 269 | `app/lib/features/catalog/catalog_admin_screen.dart:276` | ج-كتالوج | لم يُتحقق من اكتمال الأمر؛ بقيت المدخلات. راجع السجل الأصلي قبل إعادة الإرسال لتجنب تكرار المنتج أو السعر أو النشر. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 270 | `app/lib/features/catalog/catalog_admin_screen.dart:376` | ج-كتالوج | نتيجة الأمر تحتاج مراجعة السجل الأصلي؛ لم يُفعّل إرسال بديل. المدخلات محفوظة في هذه الشاشة. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 271 | `app/lib/features/catalog/catalog_hub_editor_actions.dart:181` | ج-كتالوج | لم يعتمد الحفظ. راجع الشركة النشطة والصلاحيات وحساب تسوية الجرد ومطابقة الرصيد. الكمية الموروثة بلا افتتاح موثق لا تتحول إلى حركة تلقائية. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 272 | `app/lib/features/catalog/catalog_hub_editor_dialog.dart:125` | ج-كتالوج | أدخل عدداً صحيحاً صالحاً ضمن النطاق الآمن؛ لم يُحوّل الإدخال الخاطئ إلى صفر. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 273 | `app/lib/features/catalog/catalog_hub_editor_dialog.dart:170` | ج-كتالوج | أدخل كل خاصية بصيغة الاسم=القيمة | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 274 | `app/lib/features/catalog/catalog_hub_editor_dialog.dart:316` | ج-كتالوج | ملاحظة توضيحية للعد الفعلي إن وجدت | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 275 | `app/lib/features/catalog/catalog_hub_import_actions.dart:23` | ج-كتالوج | حُفظ طلب نشر المنتج؛ راجع ظهوره في المتجر. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 276 | `app/lib/features/catalog/catalog_hub_import_actions.dart:46` | ج-كتالوج | اختر شركة أولاً | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 277 | `app/lib/features/catalog/catalog_hub_reports.dart:9` | ج-كتالوج | اختر شركة واحدة لعرض المخزون والقيود؛ لا تجمع بيانات الشركات. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 278 | `app/lib/features/catalog/catalog_hub_reports.dart:31` | ج-كتالوج | عملة غير موثقة — يلزم مراجعة القيد | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 279 | `app/lib/features/catalog/catalog_hub_reports.dart:88` | ج-كتالوج | اختر شركة واحدة بصلاحية قراءة المحاسبة لعرض الأرصدة. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 280 | `app/lib/features/catalog/catalog_hub_screen.dart:91` | ج-كتالوج | تعذر تحميل الكتالوج؛ أعد المحاولة أو راجع الصلاحيات. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 281 | `app/lib/features/catalog/catalog_hub_screen.dart:226` | ج-كتالوج | اختر الشركة المالكة للصنف | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 282 | `app/lib/features/catalog/catalog_hub_screen.dart:424` | ج-كتالوج | أضف إلى السلة | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 283 | `app/lib/features/catalog/catalog_hub_screen.dart:447` | ج-كتالوج | اختر الشركة والمستودع نفسيهما من المتجر أولاً، ثم أعد الإضافة. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 284 | `app/lib/features/catalog/catalog_hub_screen.dart:471` | ج-كتالوج | تعذرت الإضافة؛ راجع توفر المنتج والسلة. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 285 | `app/lib/features/catalog/catalog_import_export_panel.dart:82` | ج-كتالوج | تغير السياق؛ راجع السجل الأصلي. لم يُعد الإرسال. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 286 | `app/lib/features/catalog/catalog_import_export_panel.dart:86` | ج-كتالوج | توقف الاستيراد عند الصف ${_batch.attemptedRow} (${_batch.stage}). اكتمل ${_batch.completed} صفًا فقط، وسُجل إقرار ${_batch.createdIds.length} منتج. لا تعِد المل | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 287 | `app/lib/features/catalog/catalog_price_dialog.dart:65` | ج-كتالوج | لم يُتحقق من اعتماد السعر؛ راجع السجل الأصلي قبل إعادة الإرسال. بقيت القيمة هنا. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 288 | `app/lib/features/catalog/catalog_upload_session.dart:132` | ج-كتالوج | رفضت خدمة التخزين رفع الصورة؛ راجع إعدادات التخزين | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 289 | `app/lib/features/catalog/engine/catalog_engine_models.dart:277` | ج-كتالوج | اختر الشركة قبل إضافة أي منتج | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 290 | `app/lib/features/catalog/engine/catalog_engine_models.dart:285` | ج-كتالوج | اختر المستودع لتُربط الكمية بالسلة | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 291 | `app/lib/features/catalog/engine/catalog_engine_models.dart:302` | ج-كتالوج | سعر البيع يجب أن يكون أكبر من صفر | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 292 | `app/lib/features/catalog/engine/catalog_engine_models.dart:322` | ج-كتالوج | الخصم يجب أن يكون بين 0% و90% | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 293 | `app/lib/features/catalog/engine/catalog_engine_models.dart:331` | ج-كتالوج | أدخل رابط فيديو آمن يبدأ بـ https. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 294 | `app/lib/features/catalog/engine/catalog_engine_models.dart:337` | ج-كتالوج | أضف صورة واحدة على الأقل | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 295 | `app/lib/features/catalog/engine/catalog_stock.dart:55` | ج-كتالوج | الكمية يجب أن تكون أكبر من صفر | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 296 | `app/lib/features/catalog/inventory_operations_panel.dart:55` | ج-كتالوج | جارٍ فحص سجل المحاولات أو توجد حركة تحتاج مراجعة؛ لا يُسمح بمفتاح بديل. راجع السجل الأصلي والمزامنة. المسودة وpending ليستا رصيدًا رسميًا. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 297 | `app/lib/features/catalog/inventory_operations_panel.dart:62` | ج-كتالوج | مراجعة المحاولات — للقراءة فقط | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 298 | `app/lib/features/catalog/inventory_operations_panel.dart:338` | ج-كتالوج | النتيجة معلقة وتتطلب ترحيلًا خادميًا؛ لم يُعتمد تغير الرصيد. احتُفظ بمفتاح المحاولة للمراجعة دون إعادة إرسال تلقائية. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 299 | `app/lib/features/catalog/inventory_operations_panel.dart:339` | ج-كتالوج | حُفظت كمسودة محلية غير مرحلة؛ لم يتغير الرصيد الرسمي ولم تُرسل للخادم. احتُفظ بمفتاح المحاولة للمراجعة. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 300 | `app/lib/features/catalog/inventory_operations_panel.dart:348` | ج-كتالوج | لم يُتحقق من ترحيل الحركة؛ لا تُنشئ مفتاحًا أو حركة بديلة. راجع السجل الأصلي والمزامنة أولًا. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 301 | `app/lib/features/catalog/inventory_review_dialog.dart:32` | ج-كتالوج | تحتاج مراجعة | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 302 | `app/lib/features/catalog/inventory_review_dialog.dart:42` | ج-كتالوج | متوقفة للمراجعة | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 303 | `app/lib/features/catalog/inventory_review_dialog.dart:53` | ج-كتالوج | مراجعة محاولات المخزون — للقراءة فقط | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 304 | `app/lib/features/catalog/inventory_review_dialog.dart:79` | ج-كتالوج | يوجد مانع مراجعة؛ الحجز الأصلي باقٍ. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 305 | `app/lib/features/catalog/local_catalog_export.dart:13` | ج-كتالوج | اختر 1 إلى 500 صنف للتصدير | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 306 | `app/lib/features/catalog/local_catalog_export.dart:56` | ج-كتالوج | توجد صور غير محلية؛ استخدم النسخة الاحتياطية المكتملة | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 307 | `app/lib/features/catalog/local_catalog_import_dialog.dart:126` | ج-كتالوج | راجع التصنيفات واربط المستودع قبل النشر أو الاستلام. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 308 | `app/lib/features/catalog/local_catalog_import_dialog.dart:133` | ج-كتالوج | لم يكتمل الحفظ. راجع تكرار الرموز والشركة والصلاحيات، ثم أعد المعاينة. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 309 | `app/lib/features/catalog/local_catalog_import_dialog.dart:191` | ج-كتالوج | للصور اختر ZIP يحتوي CSV أو Excel وصورًا بأسماء رموز الأصناف. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 310 | `app/lib/features/catalog/local_catalog_import_dialog.dart:223` | ج-كتالوج | تُحفظ مراجع التصنيفات الأصلية للمراجعة، ولا تُنسب إلى تصنيفات غير مثبتة. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 311 | `app/lib/features/catalog/local_catalog_import_plan.dart:39` | ج-كتالوج | اختر شركة ذات عملة معتمدة | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 312 | `app/lib/features/catalog/local_catalog_import_plan.dart:43` | ج-كتالوج | اختر ملف أصناف من الحزمة | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 313 | `app/lib/features/catalog/local_catalog_import_plan.dart:70` | ج-كتالوج | استيراد المتغيرات المتعددة يحتاج مراجعة؛ لم يُحفظ شيء | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 314 | `app/lib/features/catalog/product_detail_screen.dart:381` | ج-كتالوج | تعذر تحديث السلة. راجع الاتصال وحالة المزامنة ثم أعد المحاولة. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 315 | `app/lib/features/catalog/product_purchase_controls.dart:69` | ج-كتالوج | اختر الشركة والمستودع من المتجر للمتابعة. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 316 | `app/lib/features/catalog/product_purchase_controls.dart:70` | ج-كتالوج | Select a company and warehouse in the store to continue. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 317 | `app/lib/features/catalog/product_purchase_controls.dart:143` | ج-كتالوج | تُراجع الأسعار والتوفر وتكاليف التوصيل قبل تأكيد الطلب. الإضافة إلى السلة لا تحجز المخزون. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 318 | `app/lib/features/catalog/storefront_admin_screen.dart:123` | ج-كتالوج | نتيجة الحفظ غير مؤكدة؛ لا تعِد الإرسال. أعد القراءة لمراجعة النسخة المحفوظة. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 319 | `app/lib/features/catalog/storefront_admin_screen.dart:124` | ج-كتالوج | لم يُعتمد الحفظ؛ راجع الصلاحية والنصوص والصور والتصنيفات أو أعد القراءة عند تعارض النسخ. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 320 | `app/lib/features/catalog/storefront_admin_screen.dart:199` | ج-كتالوج | اختر شركة أولًا | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 321 | `app/lib/features/catalog/storefront_admin_screen.dart:324` | ج-كتالوج | تُعرض فقط لهوية الشركة المختارة؛ يبقى الدخول العام دون اختيار شركة بخلفية محايدة. استخدم صورًا مرخصة بلا بيانات خاصة. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 322 | `app/lib/features/catalog/storefront_admin_screen.dart:425` | ج-كتالوج | راجع الألوان والصور والنصوص قبل المعاينة. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 323 | `app/lib/features/catalog/storefront_admin_screen.dart:429` | ج-كتالوج | معاينة المسودة قبل الحفظ | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 324 | `app/lib/features/catalog/storefront_admin_screen.dart:450` | ج-كتالوج | أدخل لونًا بصيغة #RRGGBB | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 325 | `app/lib/features/catalog/storefront_card_editor.dart:59` | ج-كتالوج | أدخل عنوانًا | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 326 | `app/lib/features/catalog/storefront_card_editor.dart:134` | ج-كتالوج | راجع النصوص ورابط الصورة وحجمها؛ لا تُقبل روابط خاصة أو مؤقتة. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 327 | `app/lib/features/catalog/storefront_refresh.dart:57` | ج-كتالوج | تعذرت المزامنة؛ بياناتك محفوظة للمراجعة. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 328 | `app/lib/features/catalog/storefront_refresh.dart:61` | ج-كتالوج | تم تحديث الصفحة؛ توجد تعارضات مزامنة تحتاج مراجعة. | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 329 | `app/lib/features/catalog/workspace/catalog_workspace_logic.dart:257` | ج-كتالوج | السعر يجب أن يكون أكبر من صفر | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 330 | `app/lib/features/company/category_editor_dialog.dart:158` | أخرى | العودة للمراجعة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 331 | `app/lib/features/company/category_tree_policy.dart:12` | أخرى | التصنيف الأب غير موجود أو لا يتبع الشركة الحالية. اختر أصلًا من قائمة الشركة. | حذف | يُحذف · نص تعليمي زائد (خارج النطاق المصنَّف أ/ب) |
| 332 | `app/lib/features/company/category_tree_policy.dart:13` | أخرى | أدخل اسم تصنيف صالحًا لا يتجاوز 160 حرفًا. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 333 | `app/lib/features/company/category_tree_policy.dart:14` | أخرى | تعذر إثبات صلاحية الحفظ للمستخدم والشركة الحالية. أعد تسجيل الدخول ثم راجع الشركة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 334 | `app/lib/features/company/category_tree_policy.dart:18` | أخرى | تعذر التحقق من حفظ التصنيف. راجع القائمة قبل أي محاولة أخرى. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 335 | `app/lib/features/company/category_tree_policy.dart:19` | أخرى | لم يُعتمد اكتمال الحفظ. بقيت المدخلات؛ راجع الشركة والأصل والتعارضات وقائمة التصنيفات. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 336 | `app/lib/features/company/company_categories_screen.dart:139` | أخرى | لم يُعتمد الحذف. راجع الروابط والمزامنة والصلاحيات أو أعد تحميل السجل. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 337 | `app/lib/features/company/company_categories_screen.dart:183` | أخرى | اختر شركة أولًا | حذف | يُحذف · نص تعليمي زائد (خارج النطاق المصنَّف أ/ب) |
| 338 | `app/lib/features/connect/connect_strings.dart:45` | أخرى | سيتم فحص واجهة المتجر عند الحفظ؛ لا يوجد endpoint مستقل للفحص حالياً. | حذف | يُحذف · نص تعليمي زائد (خارج النطاق المصنَّف أ/ب) |
| 339 | `app/lib/features/connect/connect_strings.dart:53` | أخرى | يتطلب OAuth إعداد تطبيق Meta وبيانات Redirect على الخادم. استخدم بيانات الربط اليدوي مؤقتاً. | حذف | يُحذف · نص تعليمي زائد (خارج النطاق المصنَّف أ/ب) |
| 340 | `app/lib/features/connect/connect_strings.dart:78` | أخرى | أدخل رابط HTTPS صالحاً بدون بيانات دخول. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 341 | `app/lib/features/connect/connect_strings.dart:82` | أخرى | أدخل رقم واتساب دولياً من 8 إلى 15 رقماً (مثال: +967700000000). | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 342 | `app/lib/features/connect/connect_strings.dart:98` | أخرى | اختر الشركة/المتجر أولاً | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 343 | `app/lib/features/connect/connect_strings.dart:98` | أخرى | Select a company/store first | حذف | يُحذف · نص تعليمي زائد (خارج النطاق المصنَّف أ/ب) |
| 344 | `app/lib/features/connect/connect_strings.dart:106` | أخرى | المساعد غير متاح حالياً. يمكنك التواصل مع المتجر. | حذف | يُحذف · نص تعليمي زائد (خارج النطاق المصنَّف أ/ب) |
| 345 | `app/lib/features/connect/connect_strings.dart:107` | أخرى | The assistant is unavailable. Please contact the store. | حذف | يُحذف · نص تعليمي زائد (خارج النطاق المصنَّف أ/ب) |
| 346 | `app/lib/features/connect/whatsapp_autoreply.dart:98` | أخرى | تم تحويل محادثتك إلى مسؤول المتجر، ويمكنك التواصل مباشرة على $ownerPhone. | حذف | يُحذف · نص تعليمي زائد (خارج النطاق المصنَّف أ/ب) |
| 347 | `app/lib/features/connect/whatsapp_autoreply.dart:164` | أخرى | حسابك كعميل نقدي جاهز، ويمكنك الطلب الآن. | حذف | يُحذف · نص تعليمي زائد (خارج النطاق المصنَّف أ/ب) |
| 348 | `app/lib/features/connect/whatsapp_cloud.dart:106` | أخرى | راجع حالة الشحنة المسجلة أو تواصل مع المسؤول؛ لا تتوفر مدة مؤكدة دون بيانات الشركة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 349 | `app/lib/features/connect/whatsapp_cloud.dart:107` | أخرى | راجع السلة وأكّد بيانات الطلب في التطبيق. المحادثة وحدها لا تؤكد إنشاء الطلب أو الدفع. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 350 | `app/lib/features/connect/whatsapp_cloud.dart:108` | أخرى | يرجى مراجعة سياسة الشركة وموافقة المسؤول؛ لا تعتمد المحادثة قبول المرتجع أو رد المبلغ. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 351 | `app/lib/features/connect/whatsapp_cloud.dart:109` | أخرى | الائتمان يتطلب مراجعة الصلاحيات والحد المعتمد في حساب الشركة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 352 | `app/lib/features/connect/whatsapp_cloud.dart:110` | أخرى | يرجى التواصل مع مسؤول الشركة لمعرفة ساعات العمل المعتمدة. | حذف | يُحذف · نص تعليمي زائد (خارج النطاق المصنَّف أ/ب) |
| 353 | `app/lib/features/connect/whatsapp_cloud.dart:113` | أخرى | يمكنك متابعة الطلب في التطبيق أو التواصل مع مسؤول الشركة. هذا رد آلي ولا يثبت استلاماً بشرياً أو موعد رد. | حذف | يُحذف · نص تعليمي زائد (خارج النطاق المصنَّف أ/ب) |
| 354 | `app/lib/features/customers/account_membership_card.dart:49` | ب | ${customerKindLabelAr[kind]} — كلمة مرورك لم تتغير. يمكنك تغييرها بأمان من حسابي. | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 355 | `app/lib/features/customers/customer_directory_panel.dart:105` | أ | لم تُحفظ العضوية. راجع صلاحية الإدارة والشركة والحساب ووجود طلب معتمد. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 356 | `app/lib/features/customers/customer_directory_panel.dart:158` | أ | لم تتغير الأرشفة؛ راجع الحساب والشركة والصلاحية. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 357 | `app/lib/features/customers/customer_membership_repository.dart:244` | أ | مرحبًا بك ضمن عملاء المتجر المشتركين. كلمة مرورك لم تتغير؛ يمكنك تغييرها بأمان من حسابي. | حذف | يُحذف · نص تعليمي زائد خارج الحقول (فئة أ) |
| 358 | `app/lib/features/customers/customer_registration.dart:26` | أ | بانتظار مراجعة الإدارة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 359 | `app/lib/features/customers/customer_registration_screen.dart:22` | أ | التسجيل عبر واتساب غير متاح الآن. استخدم «حسابي». | حذف | يُحذف · نص تعليمي زائد خارج الحقول (فئة أ) |
| 360 | `app/lib/features/navigation/navigation_catalog.dart:98` | ج-كتالوج | مراجعة إثباتات الدفع والتحصيل | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 361 | `app/lib/features/notifications/notifications_screen.dart:107` | أ | Unable to update this notice. Please retry. | حذف | يُحذف · نص تعليمي زائد خارج الحقول (فئة أ) |
| 362 | `app/lib/features/orders/account_address_editor.dart:131` | ب | تغير السياق بعد بدء الحفظ؛ راجع قائمة العناوين. لا تعِد الإرسال من هذه النافذة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 363 | `app/lib/features/orders/account_address_editor.dart:162` | ب | لم يثبت اكتمال الحفظ. بقيت المدخلات؛ راجع قائمة العناوين والمزامنة قبل محاولة جديدة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 364 | `app/lib/features/orders/account_address_editor.dart:236` | ب | العودة للمراجعة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 365 | `app/lib/features/orders/account_screen.dart:113` | ب | يجب تغيير كلمة المرور قبل متابعة استخدام الحساب. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 366 | `app/lib/features/orders/account_screen.dart:166` | ب | عرض التنبيهات وتحديث حالتها | إبقاء | — · تحذير مالي/قانوني/أمني أو حالة — يبقى |
| 367 | `app/lib/features/orders/account_screen.dart:260` | ب | اختر شركة متاحة لحسابك من المتجر قبل إضافة عنوان. | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 368 | `app/lib/features/orders/account_screen.dart:261` | ب | Select an available company in the store before adding an address. | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 369 | `app/lib/features/orders/customer_return_request.dart:58` | أ | طلبات إرجاع العميل — بانتظار المراجعة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 370 | `app/lib/features/orders/customer_return_request.dart:94` | أ | اذكر الأصناف والسبب. تراجع الإدارة الطلب وفق السياسة المعتمدة، دون تنفيذ مالي تلقائي. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 371 | `app/lib/features/orders/customer_return_request.dart:118` | أ | إرسال طلب المراجعة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 372 | `app/lib/features/orders/customer_return_request.dart:128` | أ | تعذر تقديم الطلب. راجع الحساب والشركة والاستلام المثبت. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 373 | `app/lib/features/orders/customer_return_request.dart:139` | أ | حُفظ طلب الإرجاع للمراجعة، دون تغيير الفاتورة أو صرف مبلغ. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 374 | `app/lib/features/orders/customer_return_review.dart:11` | أ | تحت المراجعة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 375 | `app/lib/features/orders/customer_return_review.dart:14` | أ | بانتظار المراجعة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 376 | `app/lib/features/orders/customer_return_review.dart:40` | أ | مراجعة طلب الإرجاع | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 377 | `app/lib/features/orders/customer_return_review.dart:72` | أ | مراجعة طلب الإرجاع | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 378 | `app/lib/features/orders/customer_return_review.dart:78` | أ | المراجعة لا تنشئ مردودًا أو سند صرف. لا تغلق الطلب «معالجًا» إلا بربطه بمستند المرتجع المعتمد من نفس الطلب والشركة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 379 | `app/lib/features/orders/customer_return_review.dart:120` | أ | ملاحظة المراجعة أو سبب الرفض | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 380 | `app/lib/features/orders/customer_return_review.dart:166` | أ | حُفظ قرار المراجعة دون إنشاء قيد أو صرف تلقائي. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 381 | `app/lib/features/orders/customer_statement_strings.dart:13` | أ | اختر العميل | إبقاء | — · نص زر/رابط قصير |
| 382 | `app/lib/features/orders/customer_statement_strings.dart:13` | أ | Choose a customer | إبقاء | — · نص زر/رابط قصير |
| 383 | `app/lib/features/orders/customer_statement_strings.dart:21` | أ | اختر عميلاً لعرض كشف حسابه | حذف | يُحذف · نص تعليمي زائد خارج الحقول (فئة أ) |
| 384 | `app/lib/features/orders/customer_statement_strings.dart:22` | أ | Choose a customer to view their statement | حذف | يُحذف · نص تعليمي زائد خارج الحقول (فئة أ) |
| 385 | `app/lib/features/orders/guest_authority_card.dart:84` | أ | راجع سلة زيارتك وطلباتها لدى المتجر قبل تأكيد الربط. بيانات هذا الجهاز لا تنتقل بهذه الخطوة، ولا يُفعّل حساب جديد أو يُؤكد رقم الهاتف. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 386 | `app/lib/features/orders/guest_authority_card.dart:90` | أ | اتصل بالمتجر واختر الشركة الصحيحة للمتابعة. لن تُنقل بيانات هذا الجهاز. | إبقاء | — · تحذير مالي/قانوني/أمني أو حالة — يبقى |
| 387 | `app/lib/features/orders/guest_authority_card.dart:101` | أ | ], arabic: true)}. لم يتأكد الربط بعد. | حذف | يُحذف · نص تعليمي زائد خارج الحقول (فئة أ) |
| 388 | `app/lib/features/orders/guest_authority_card.dart:141` | أ | مراجعة تأكيد الربط | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 389 | `app/lib/features/orders/guest_authority_card.dart:167` | أ | تأكيد المراجعة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 390 | `app/lib/features/orders/guest_authority_card.dart:171` | أ | سيتم الاتصال بالمتجر لمتابعة زيارتك على هذا الجهاز. لن تُرسل سلة هذا الجهاز أو طلباته ولن يُفعّل حساب جديد. | إبقاء | — · تحذير مالي/قانوني/أمني أو حالة — يبقى |
| 391 | `app/lib/features/orders/guest_authority_card.dart:172` | أ | سيتم التحقق من حسابك وزيارتك لدى المتجر للعرض فقط. لن يتم الربط دون تأكيد منك. | حذف | يُحذف · نص تعليمي زائد خارج الحقول (فئة أ) |
| 392 | `app/lib/features/orders/guest_authority_card.dart:218` | أ | لم تكتمل المراجعة. تحقق من الاتصال وحسابك والشركة المختارة. لم تُنقل بياناتك أو تُحذف زيارتك السابقة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 393 | `app/lib/features/orders/guest_authority_card.dart:269` | أ | تعذر اعتماد طلب جديد. راجع النطاق والعملية المحفوظة؛ لا تُنشئ طلبًا بديلًا لنتيجة غير مؤكدة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 394 | `app/lib/features/orders/guest_authority_card.dart:297` | أ | راجع حالة الطلب أعلاه. إذا احتاج مراجعة فلا تُنشئ طلبًا جديدًا بديلًا. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 395 | `app/lib/features/orders/guest_link_status_label.dart:8` | أ | بحاجة إلى مراجعة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 396 | `app/lib/features/orders/guest_link_status_label.dart:9` | أ | لم يتأكد الربط بعد | حذف | يُحذف · نص تعليمي زائد خارج الحقول (فئة أ) |
| 397 | `app/lib/features/orders/local_order_receipt_actions.dart:56` | أ | تعذر تجهيز الإيصال؛ راجع ملف الشركة والصلاحيات. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 398 | `app/lib/features/orders/order_desk_collection.dart:101` | أ | يجب بقاء منتج واحد على الأقل، ولا يمكن تعديل طلب معتمد. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 399 | `app/lib/features/orders/order_desk_collection.dart:211` | أ | أدخل المبلغ المطلوب تحصيله | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 400 | `app/lib/features/orders/order_desk_collection.dart:228` | أ | أدخل مبلغاً موجباً لا يتجاوز الرصيد. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 401 | `app/lib/features/orders/order_desk_screens.dart:91` | أ | ليس لديك صلاحية هذا القسم. راجع شاشة الصلاحيات. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 402 | `app/lib/features/orders/order_desk_screens.dart:177` | أ | لا توجد طلبات بانتظار الموافقة. يمكنك عرض الأرشيف من فلتر الكل. | حذف | يُحذف · نص تعليمي زائد خارج الحقول (فئة أ) |
| 403 | `app/lib/features/orders/order_desk_screens.dart:298` | أ | إثبات الدفع بانتظار المراجعة الإدارية | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 404 | `app/lib/features/orders/order_desk_screens.dart:408` | أ | توقف الشحن: راجع حسابات المخزون والتكلفة والتوصيل وصلاحيتها للعملة المحددة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 405 | `app/lib/features/orders/order_desk_screens.dart:411` | أ | توقف الشحن: توجد حركة سابقة غير مطابقة. يلزم مراجعتها دون إنشاء حركة مكررة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 406 | `app/lib/features/orders/order_desk_tax.dart:96` | أ | أدخل خصماً غير سالب لا يتجاوز قيمة البضائع. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 407 | `app/lib/features/orders/order_desk_tax.dart:154` | أ | لم يُحفظ الخصم. حدّث الطلب وراجع الصلاحيات وحالة الاعتماد وإثباتات الدفع. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 408 | `app/lib/features/orders/order_tracking_screen.dart:99` | أ | تم تأكيد استلامك. اكتملت متابعة هذا الطلب؛ يمكنك التواصل مع خدمة العملاء بشأن طلب إرجاع مستقل. | حذف | يُحذف · نص تعليمي زائد خارج الحقول (فئة أ) |
| 409 | `app/lib/features/orders/orders_screen.dart:254` | أ | تنبيه: إيصال الطلب المحلي ليس فاتورة رسمية ولا يثبت الدفع، وخصوصاً عند بقاء الطلب معلّقاً. | إبقاء | — · تحذير مالي/قانوني/أمني أو حالة — يبقى |
| 410 | `app/lib/features/orders/sales_aftercare_panel.dart:90` | أ | اختر المحصل أو الموصل المعيّن للطلب | حذف | يُحذف · نص تعليمي زائد خارج الحقول (فئة أ) |
| 411 | `app/lib/features/orders/sales_aftercare_panel.dart:96` | أ | أدخل كمية صحيحة وسببًا لا يقل عن خمسة أحرف | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 412 | `app/lib/features/orders/sales_aftercare_panel.dart:98` | أ | المهلة يجب أن تكون عددًا صحيحًا من 0 إلى 720 ساعة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 413 | `app/lib/features/orders/sales_aftercare_panel.dart:114` | أ | اختر شركة وسجّل الدخول أولًا | حذف | يُحذف · نص تعليمي زائد خارج الحقول (فئة أ) |
| 414 | `app/lib/features/orders/sales_aftercare_settlement_ui.dart:49` | أ | لا ينفذ التطبيق تحويلاً بنكياً أو محفظياً. الحجز لا يصرف مالاً. ترحيل الصرف اليدوي يتطلب دليلاً ومراجعاً مخولاً آخر؛ عند الشك يظل المبلغ محجوزاً. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 415 | `app/lib/features/orders/sales_aftercare_settlement_ui.dart:93` | أ | رفض موثق دون أثر — أعد المراجعة قبل طلب جديد | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 416 | `app/lib/features/orders/sales_aftercare_settlement_ui.dart:262` | أ | ثبت رفض الطلب دون أثر مع حفظ أصله ودليله؛ راجع الحالة الحالية قبل إنشاء طلب جديد. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 417 | `app/lib/features/orders/sales_aftercare_settlement_ui.dart:275` | أ | لم يُؤكد القرار. إن وُجد طلب معلق فأعده بنفس المفتاح؛ التعارض أو الرفض الدائم يحتاج مراجعة دون حذف الأدلة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 418 | `app/lib/features/orders/sales_aftercare_settlement_ui.dart:374` | أ | اختر حساب الصرف | إبقاء | — · نص زر/رابط قصير |
| 419 | `app/lib/features/orders/sales_aftercare_settlement_ui.dart:403` | أ | راجعت دليلاً مستقلاً بأن الصرف نُفذ فعلاً. لا أطلب من التطبيق تنفيذ التحويل. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 420 | `app/lib/features/orders/sales_return_inspection_ui.dart:110` | أ | اختر الحالة الفعلية | إبقاء | — · نص زر/رابط قصير |
| 421 | `app/lib/features/orders/sales_return_inspection_ui.dart:123` | أ | ملاحظات الفحص | إبقاء | — · نص زر/رابط قصير |
| 422 | `app/lib/features/payments/customer_payment_app_launch.dart:89` | أ | لا يوجد تكامل تطبيق معتمد؛ لا تنشئ محاولة دفع بديلة، وراجع وسيلة التحويل مع الشركة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 423 | `app/lib/features/payments/customer_payment_app_launch.dart:103` | أ | اختر تطبيق الدفع | إبقاء | — · نص زر/رابط قصير |
| 424 | `app/lib/features/payments/customer_payment_app_launch.dart:154` | أ | لم يُؤكد إطلاق الدفع. قد توجد محاولة محفوظة؛ لا تكررها أو تبدّل وسيلتها قبل مراجعة الأدلة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 425 | `app/lib/features/payments/customer_payment_proof_actions.dart:19` | أ | قيد المراجعة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 426 | `app/lib/features/payments/customer_payment_proof_actions.dart:80` | أ | أُرسل الإثبات للمراجعة: $amount | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 427 | `app/lib/features/payments/customer_payment_proof_section.dart:180` | أ | يوجد إثبات قيد المراجعة؛ لا ترسل إثباتاً آخر لهذا الرصيد. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 428 | `app/lib/features/payments/customer_payment_proof_section.dart:217` | أ | لا توجد طريقة تحويل مفعلة لهذه العملة حالياً. يرجى التواصل مع الشركة. | حذف | يُحذف · نص تعليمي زائد خارج الحقول (فئة أ) |
| 429 | `app/lib/features/payments/customer_payment_proof_section.dart:305` | أ | أدخل المرجع الظاهر في إيصال التحويل | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 430 | `app/lib/features/payments/customer_payment_proof_section.dart:306` | أ | Enter the reference shown by your transfer provider | حذف | يُحذف · نص تعليمي زائد خارج الحقول (فئة أ) |
| 431 | `app/lib/features/payments/customer_payment_proof_section.dart:338` | أ | إرسال للمراجعة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 432 | `app/lib/features/payments/local_payment_service.dart:447` | أ | مراجعة الدفع | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 433 | `app/lib/features/payments/payment_proof_details_fields.dart:61` | أ | أدخل مبلغاً موجباً لا يتجاوز الرصيد المستحق | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 434 | `app/lib/features/payments/payment_proof_review_panel.dart:143` | أ | نتيجة المراجعة تحتاج التحقق من السجل الأصلي والسند المرتبط؛ لم يُفعّل إرسال بديل. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 435 | `app/lib/features/payments/payment_proof_review_panel.dart:265` | أ | تعذر اعتماد التحقق؛ راجع الحساب والمرجع والصلاحية والرصيد، ولا تكرر التحصيل يدوياً. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 436 | `app/lib/features/purchasing/purchase_invoice_detail_screen.dart:25` | ب | اختر الشركة أولاً | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 437 | `app/lib/features/purchasing/purchase_invoice_fields.dart:112` | ب | اختر المورد | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 438 | `app/lib/features/purchasing/purchase_invoice_fields.dart:130` | ب | اختر المخزن | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 439 | `app/lib/features/purchasing/purchase_invoice_fields.dart:154` | ب | يجب أن يطابق السعر المعتمد في إعدادات العملات؛ يُرحّل قيد واحد بالعملة الوظيفية. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 440 | `app/lib/features/purchasing/purchase_invoice_fields.dart:194` | ب | اختر حساب الدفع | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 441 | `app/lib/features/purchasing/purchase_invoice_fields.dart:340` | ب | أدخل كمية صحيحة موجبة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 442 | `app/lib/features/purchasing/purchase_invoice_fields.dart:359` | ب | أدخل التكلفة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 443 | `app/lib/features/purchasing/purchase_invoice_fields.dart:365` | ب | أدخل مبلغاً صحيحاً بدقة العملة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 444 | `app/lib/features/purchasing/purchase_invoice_fields.dart:422` | ب | أدخل 15 لنسبة 15%؛ تُحسب بعد خصم السطر. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 445 | `app/lib/features/purchasing/purchase_invoice_screen.dart:137` | ب | مراجعة قبل الترحيل | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 446 | `app/lib/features/purchasing/purchase_invoice_screen.dart:341` | ب | راجع تسجيل عملة الشركة أو عملة الفاتورة الأصلية قبل المتابعة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 447 | `app/lib/features/purchasing/purchase_invoice_screen.dart:420` | ب | مراجعة المردود | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 448 | `app/lib/features/purchasing/purchase_invoice_screen.dart:421` | ب | مراجعة الفاتورة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 449 | `app/lib/features/purchasing/purchase_invoice_supplier.dart:43` | ب | أدخل اسم المورد. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 450 | `app/lib/features/purchasing/purchase_invoice_supplier.dart:63` | ب | اختر حساب خصوم تحليلياً صالحاً. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 451 | `app/lib/features/purchasing/purchase_invoice_supplier.dart:110` | ب | تعذر تسجيل المورد. راجع الصلاحيات والاسم وحساب المورد ودعمه للعملة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 452 | `app/lib/features/purchasing/purchase_invoice_totals.dart:247` | ب | اختر حساب الدفع النقدي | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 453 | `app/lib/features/purchasing/purchase_invoice_totals.dart:317` | ب | تعذر الترحيل بأمان. لم يُؤكد نجاح الحفظ؛ راجع المستند قبل إعادة المحاولة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 454 | `app/lib/features/purchasing/purchase_invoice_totals.dart:328` | ب | هذه الشاشة للترحيل المحلي فقط. استخدم مسار المشتريات الخادمي لشركة الخدمة. | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 455 | `app/lib/features/purchasing/purchase_invoice_totals.dart:331` | ب | المستند أو حركته التاريخية غير مطابقين للعقد. يلزم مراجعة؛ لم تُعدّل البيانات القديمة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 456 | `app/lib/features/purchasing/purchase_invoice_totals.dart:333` | ب | تغيّر سعر أو ربط حساب أو أساس تكلفة منذ المعاينة. أعد عرض المستند وراجعه قبل الترحيل؛ لم تُحفظ حركة جديدة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 457 | `app/lib/features/purchasing/purchase_invoice_totals.dart:339` | ب | توقف الترحيل: أساس فروق المستند أو الربط التاريخي غير مطابق. راجع المستند الأصلي دون تغييره. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 458 | `app/lib/features/purchasing/purchase_invoice_totals.dart:343` | ب | يجب أن يطابق المردود مورد الفاتورة ومخزنها وعملتها وسعرها المثبت. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 459 | `app/lib/features/purchasing/purchase_invoice_totals.dart:346` | ب | توقفت العملية: قيمة المخزون لا تطابق الدفتر. راجع التاريخ دون حذفه أو تجاوز المطابقة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 460 | `app/lib/features/purchasing/purchase_invoice_totals.dart:354` | ب | الدفع النقدي الأجنبي محجوب حتى ربط رصيد العملة الأجنبية وقيمتها الدفترية. استخدم المسار المعتمد؛ لا يُفترض سعر أو رصيد. | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 461 | `app/lib/features/purchasing/purchase_invoice_totals.dart:365` | ب | راجع الحساب التحليلي النشط وربط المورد/الدفع ودعمه للعملة الوظيفية. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 462 | `app/lib/features/purchasing/purchase_invoice_totals.dart:367` | ب | يجب أن ينتمي الصنف والمخزن إلى الشركة والمخزن المختارين. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 463 | `app/lib/features/purchasing/purchase_invoice_totals.dart:372` | ب | راجع الكمية والتكلفة والخصم والضريبة وحدود المبلغ. الصنف لا يتكرر في المستند. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 464 | `app/lib/features/purchasing/purchase_invoice_totals.dart:375` | ب | أضف بندًا واحدًا على الأقل | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 465 | `app/lib/features/purchasing/purchase_invoice_totals.dart:377` | ب | الإجمالي يجب أن يكون أكبر من صفر | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 466 | `app/lib/features/purchasing/purchase_monetary_panel.dart:133` | ب | أدخل سعر الصرف المعتمد في إعدادات العملات، ولا يُقبل سعر يدوي غير مطابق. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 467 | `app/lib/features/purchasing/purchase_monetary_panel.dart:137` | ب | توقفت العملية لعدم مطابقة الأدلة أو دفتر المورد؛ يلزم مراجعة التاريخ دون حذفه. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 468 | `app/lib/features/purchasing/purchase_monetary_panel.dart:139` | ب | تغير أساس المعاينة أو السعر أو الرصيد؛ أعد المعاينة قبل الحفظ. | حذف + تلميح داخل الحقل | Placeholder داخل الحقل · تعليمات خارج الحقل — تُستبدل بـ Placeholder |
| 469 | `app/lib/features/purchasing/purchase_monetary_panel.dart:145` | ب | يجب إعداد حساب تحليلي قائم مخصص لفروق العملة، يدعم العملة الوظيفية. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 470 | `app/lib/features/purchasing/purchase_monetary_panel.dart:147` | ب | تعذر اعتماد العملية. راجع السبب والصلاحيات والشركة والحساب والسعر والمبلغ. [$code] | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 471 | `app/lib/features/purchasing/purchase_monetary_panel.dart:273` | ب | حتى 6 منازل؛ للعملة الوظيفية أدخل 1 | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 472 | `app/lib/features/purchasing/supplier_fx_correction_controls.dart:89` | ب | أدخل سبب المراجعة في عشرة أحرف على الأقل. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 473 | `app/lib/features/purchasing/supplier_fx_correction_controls.dart:90` | ب | تعذرت المراجعة دون تعديل المستندات. [$code] | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 474 | `app/lib/features/purchasing/supplier_fx_correction_controls.dart:133` | ب | مراجعة فرق السداد التاريخي بعد إعادة التقييم | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 475 | `app/lib/features/purchasing/supplier_fx_correction_controls.dart:147` | ب | سبب مراجعة فرق السداد التاريخي | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 476 | `app/lib/features/reports/cost_center_admin_screen.dart:92` | أخرى | يلزم الرجوع إلى السجل الأصلي ومراجعة النتيجة قبل إجراء جديد. أعد فتح الشاشة من السياق الحالي. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 477 | `app/lib/features/reports/cost_center_admin_screen.dart:391` | أخرى | لم يُتحقق من اعتماد الإجراء. راجع السجل الأصلي قبل المحاولة؛ لا منح أو تعيين محلي بديل عند انقطاع الاتصال. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 478 | `app/lib/features/reports/financial_report_print.dart:11` | أخرى | ميزان المراجعة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 479 | `app/lib/features/reports/financial_report_results.dart:156` | أخرى | يتطلب مراجعة — غير معتمد | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 480 | `app/lib/features/reports/financial_report_results.dart:200` | أخرى | عدد القيود التي تتطلب مراجعة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 481 | `app/lib/features/reports/report_catalog.dart:28` | ج-كتالوج | ميزان المراجعة | إبقاء | — · فئة محصَّنة (صفر تعديل) |
| 482 | `app/lib/features/reports/report_filter_sheet.dart:107` | أخرى | اختر الفلتر | حذف | يُحذف · نص تعليمي زائد (خارج النطاق المصنَّف أ/ب) |
| 483 | `app/lib/features/reports/report_filter_sheet.dart:219` | أخرى | تحقق من الفترة، واختر الحساب وعملة واحدة للتقرير المالي. | إبقاء | — · تحذير مالي/قانوني/أمني أو حالة — يبقى |
| 484 | `app/lib/features/reports/reports_hub_screen.dart:167` | أخرى | اختر نوع التقرير والفترة والعملة من الفلتر لعرض النتائج. | حذف | يُحذف · نص تعليمي زائد (خارج النطاق المصنَّف أ/ب) |
| 485 | `app/lib/features/shipping/carrier_assignment_action.dart:70` | أ | أضف شركة فعالة من إدارة شركات الشحن والتوصيل أولًا. | حذف | يُحذف · نص تعليمي زائد خارج الحقول (فئة أ) |
| 486 | `app/lib/features/shipping/delivery_categories_cloud.dart:19` | أ | ]} · سيعاد إرسال الطلب نفسه فقط. التعارض يتطلب مراجعة ولا يمسح تلقائياً. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 487 | `app/lib/features/shipping/delivery_categories_cloud.dart:48` | أ | رفض دون أثر — حدّث الفئة وراجعها قبل طلب جديد | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 488 | `app/lib/features/shipping/delivery_categories_cloud.dart:74` | أ | أضف فئة واربطها بخدمة كتالوج وحساب إيراد توصيل معتمدين. | حذف | يُحذف · نص تعليمي زائد خارج الحقول (فئة أ) |
| 489 | `app/lib/features/shipping/delivery_categories_cloud.dart:118` | أ | حُفظ رفض الخادم دون أثر؛ حدّث الفئة وراجع التعديل قبل طلب جديد. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 490 | `app/lib/features/shipping/delivery_categories_screen.dart:69` | أ | اختر شركة أولاً | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 491 | `app/lib/features/shipping/delivery_categories_screen.dart:81` | أ | لا توجد فئات توصيل بعد. أضف فئة. | حذف | يُحذف · نص تعليمي زائد خارج الحقول (فئة أ) |
| 492 | `app/lib/features/shipping/delivery_categories_screen.dart:184` | أ | عملة فئة التوصيل غير متاحة. راجع سجل العملات قبل التعديل. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 493 | `app/lib/features/shipping/delivery_categories_screen.dart:252` | أ | أدخل مناطق مميزة وصحيحة؛ منطقة واحدة في كل سطر | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 494 | `app/lib/features/shipping/delivery_categories_screen.dart:277` | أ | أدخل المبلغ | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 495 | `app/lib/features/shipping/delivery_categories_screen.dart:282` | أ | اختر العملة أولاً | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 496 | `app/lib/features/shipping/delivery_categories_screen.dart:286` | أ | أدخل مبلغاً صحيحاً لهذه العملة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 497 | `app/lib/features/shipping/delivery_categories_screen.dart:336` | أ | لم يُعتمد الحفظ؛ راجع الصلاحيات والشركة والعملة ثم أعد المحاولة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 498 | `app/lib/features/shipping/delivery_category_cloud_editor.dart:95` | أ | اختر العملة | إبقاء | — · نص زر/رابط قصير |
| 499 | `app/lib/features/shipping/delivery_category_cloud_editor.dart:141` | أ | اختر خدمة فعلية | إبقاء | — · نص زر/رابط قصير |
| 500 | `app/lib/features/shipping/delivery_category_cloud_editor.dart:163` | أ | اختر حساب الشركة | إبقاء | — · نص زر/رابط قصير |
| 501 | `app/lib/features/shipping/delivery_category_cloud_editor.dart:172` | أ | الضريبة تحسبها سياسة الشركة. السعر الجديد لا يغير الطلبات والفواتير المعتمدة. اختر الخدمة مرة واحدة ولا تضفها إلى سلة البضائع أيضاً. | إبقاء | — · تحذير مالي/قانوني/أمني أو حالة — يبقى |
| 502 | `app/lib/features/shipping/delivery_category_cloud_editor.dart:184` | أ | العودة لمراجعة الطلب بنفس المفتاح | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 503 | `app/lib/features/shipping/delivery_category_cloud_editor.dart:203` | أ | تغير سياق الشركة أو الجلسة؛ أغلق النافذة وراجع السياق. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 504 | `app/lib/features/shipping/delivery_category_cloud_editor.dart:244` | أ | حفظ بالمراجعة الحالية | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 505 | `app/lib/features/shipping/local_partner_editor.dart:225` | أ | ملاحظات الاتفاق / المصدر (اختياري) | حذف | يُحذف · نص تعليمي زائد خارج الحقول (فئة أ) |
| 506 | `app/lib/features/shipping/local_partner_editor.dart:276` | أ | لم يُحفظ: راجع الاسم والحسابات والعملات والمبالغ والصلاحيات الحالية. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 507 | `app/lib/features/shipping/local_partners_screen.dart:36` | أ | تعذر إكمال الإجراء؛ راجع الصلاحيات والسياق والحسابات. لم يُنشأ أي دفع. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 508 | `app/lib/features/shipping/local_partners_screen.dart:82` | أ | مصادر محلية اختيارية: أسماء ومناطق ومراجع وربط SKU وصفي. لا استيراد أو نشر أو مزامنة تلقائية ولا التزام محاسبي من مجرد إضافة المصدر. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 509 | `app/lib/features/store_engine/store_reports_screen.dart:36` | أخرى | اختر شركة من أعلى الشاشة لعرض تقاريرها | حذف | يُحذف · نص تعليمي زائد (خارج النطاق المصنَّف أ/ب) |
| 510 | `app/lib/modules/assistant/application/local_assistant_engine.dart:94` | أخرى | لا توجد معلومة معتمدة ضمن نطاقك. راجع المسؤول؛ لم تُنفذ أي عملية. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 511 | `app/lib/modules/assistant/chat_engine/domain/local_store_knowledge.dart:20` | أخرى | }، والإجمالي النهائي من السلة بعد الشحن المعتمد. تحب أساعدك تراجع الطلب؟ | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 512 | `app/lib/modules/assistant/chat_engine/domain/local_store_knowledge.dart:26` | أخرى | الكمية المتاحة حاليًا صفر؛ راجع البدائل. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 513 | `app/lib/modules/assistant/chat_engine/domain/local_store_knowledge.dart:27` | أخرى | التوفر غير مؤكد من البيانات الحالية؛ راجع بطاقة المنتج أو خدمة العملاء. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 514 | `app/lib/modules/assistant/chat_engine/domain/local_store_knowledge.dart:30` | أخرى | يوجد عرض منشور لهذا المنتج؛ راجع شروطه في البطاقة والسلة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 515 | `app/lib/modules/assistant/chat_engine/domain/local_store_knowledge.dart:37` | أخرى | )}. إثبات التحويل يحتاج مراجعة؛ الدردشة لا تؤكد السداد. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 516 | `app/lib/modules/assistant/chat_engine/domain/local_store_knowledge.dart:60` | أخرى | تمام، أراجع لك التفاصيل وأرد عليك بالمعلومة المعتمدة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 517 | `app/lib/modules/assistant/chat_engine/domain/local_store_knowledge.dart:61` | أخرى | شكرًا لتواصلك. سأراجع التفاصيل وأوافيك بالمعلومة المعتمدة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 518 | `app/lib/modules/assistant/chat_engine/infrastructure/local_engine_mixin.dart:328` | أخرى | شكرًا لتواصلك. أراجع طلبك وأوافيك بالمعلومة المعتمدة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 519 | `app/lib/modules/assistant/chat_engine/presentation/chat_engine_view.dart:132` | أخرى | اختر جهة إعادة التوجيه | حذف | يُحذف · نص تعليمي زائد (خارج النطاق المصنَّف أ/ب) |
| 520 | `app/lib/modules/assistant/chat_engine/presentation/chat_engine_view.dart:200` | أخرى | إدراج للمراجعة دون إرسال | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 521 | `app/lib/modules/assistant/chat_engine/presentation/chat_guest_gate.dart:46` | أخرى | اختر الشركة أولًا. | حذف | يُحذف · نص تعليمي زائد (خارج النطاق المصنَّف أ/ب) |
| 522 | `app/lib/modules/assistant/chat_engine/presentation/chat_product_card.dart:125` | أخرى | تعذرت الإضافة. راجع التوفر والخيارات من بطاقة المنتج. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 523 | `app/lib/modules/assistant/chat_engine/presentation/chat_product_card.dart:138` | أخرى | أضف للسلة | حذف | يُحذف · نص تعليمي زائد (خارج النطاق المصنَّف أ/ب) |
| 524 | `app/lib/modules/assistant/chat_engine/presentation/chat_voice.dart:103` | أخرى | اضغط مطولًا لتسجيل رسالة صوتية | حذف | يُحذف · نص تعليمي زائد (خارج النطاق المصنَّف أ/ب) |
| 525 | `app/lib/modules/assistant/chat_engine/presentation/product_chat_share.dart:21` | أخرى | سجّل دخولًا موثقًا واختر الشركة لبدء المحادثة. | حذف | يُحذف · نص تعليمي زائد (خارج النطاق المصنَّف أ/ب) |
| 526 | `app/lib/modules/assistant/chat_engine/presentation/product_chat_share.dart:35` | أخرى | اختر جهة خدمة منشورة. لن يُرسل شيء قبل التأكيد. | إبقاء | — · تحذير مالي/قانوني/أمني أو حالة — يبقى |
| 527 | `app/lib/modules/assistant/domain/assistant_context.dart:80` | أخرى | مراجعة الطلبات والموافقات | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 528 | `app/lib/modules/assistant/domain/assistant_context.dart:101` | أخرى | كيف أراجع السلة قبل تأكيد الطلب؟ | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 529 | `app/lib/modules/assistant/domain/assistant_context.dart:106` | أخرى | كيف أتتبع طلبي وأراجع حالة الدفع؟ | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 530 | `app/lib/modules/assistant/domain/assistant_context.dart:165` | أخرى | ما الذي أراجعه قبل الموافقة على الطلب؟ | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 531 | `app/lib/modules/assistant/domain/assistant_context.dart:192` | أخرى | كيف أراجع الرصيد والسندات قبل التحصيل؟ | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 532 | `app/lib/modules/assistant/domain/assistant_context.dart:226` | أخرى | ما الذي أراجعه قبل اعتماد المشتريات؟ | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 533 | `app/lib/modules/assistant/domain/assistant_operational_knowledge.dart:11` | أخرى | من حساب المالك افتح البيانات المحلية ثم تصدير نسخة SQLite. النسخ والاستعادة لجميع الشركات في مساحة العمل، لا للشركة المختارة وحدها. احفظ الملف وكلمة مروره منفصل | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 534 | `app/lib/modules/assistant/domain/assistant_operational_knowledge.dart:16` | أخرى | اختر الشركة بعد تسجيل الدخول من الفلتر الموجود. المالك له صلاحيات مساحة العمل؛ المستخدم المستقل لا يرى إلا الشركات المصرح بها. اختيار شركة لا يجعل حساب المالك ح | حذف | يُحذف · نص تعليمي زائد (خارج النطاق المصنَّف أ/ب) |
| 535 | `app/lib/modules/assistant/domain/assistant_operational_knowledge.dart:30` | أخرى | مراجعة المشتريات والموردين | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 536 | `app/lib/modules/assistant/domain/assistant_order_guidance.dart:3` | أخرى | ليس لديك صلاحية الدخول إلى شاشة التحصيل، يرجى التواصل مع المسؤول المختص. | حذف | يُحذف · نص تعليمي زائد (خارج النطاق المصنَّف أ/ب) |
| 537 | `app/lib/modules/assistant/domain/assistant_order_guidance.dart:6` | أخرى | راجع الأصناف والكميات والسعر وطريقة الدفع، ثم وافق من شاشة الموافقات بصلاحيتك. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 538 | `app/lib/modules/assistant/domain/assistant_order_guidance.dart:7` | أخرى | راجع اختيار المحصل والموصل وحساب التحصيل من إجراءات الطلب، ثم ابدأ التجهيز. لا ينشئ المساعد تعيينًا أو سندًا. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 539 | `app/lib/modules/assistant/domain/assistant_order_guidance.dart:10` | أخرى | أكد العميل الاستلام. راجع الرصيد والسندات في شاشة التحصيل؛ تأكيد الاستلام ليس دفعة ولا يبرر سندًا مكررًا. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 540 | `app/lib/modules/assistant/domain/assistant_order_guidance.dart:11` | أخرى | راجع المستند الأصلي؛ لا تستكمل الشحن أو التحصيل تلقائيًا لطلب ملغى أو مرفوض أو مرتجع. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 541 | `app/lib/modules/assistant/domain/assistant_order_guidance.dart:16` | أخرى | التحويل البنكي أو المحفظة: استخدم الحساب المنشور فقط. رفع الإثبات لا يعني اعتماده؛ راجعه في شاشة التحصيل. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 542 | `app/lib/modules/assistant/domain/assistant_order_guidance.dart:17` | أخرى | الآجل: يحتاج أهلية وحد ائتمان معتمدين. تعهد الاستلام ليس سدادًا؛ راجع المديونية ومواعيد التحصيل من مصادرها. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 543 | `app/lib/modules/assistant/domain/assistant_order_guidance.dart:18` | أخرى | راجع طريقة الدفع المحفوظة في الطلب. لا تفترض حسابًا أو خصمًا أو حالة سداد غير موثقة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 544 | `app/lib/modules/assistant/infrastructure/assistant_commerce_knowledge.dart:60` | أخرى | عدد أصناف السلة في المستودع المختار: ${mine.length}. افتح السلة لمراجعة إجماليها المعتمد دون جمع عملات مختلفة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 545 | `app/lib/modules/assistant/infrastructure/assistant_commerce_knowledge.dart:104` | أخرى | طرق التحويل المعروضة من إعدادات الشركة المنشورة فقط. مرجع التحويل أو رفع صورة إثبات ليس تأكيد وصول مبلغ؛ تراجع المالية الإثبات. لا تشارك الرقم السري أو رمز OTP  | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 546 | `app/lib/modules/assistant/infrastructure/assistant_commerce_knowledge.dart:112` | أخرى | راجع الطريقة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 547 | `app/lib/modules/assistant/infrastructure/assistant_commerce_knowledge.dart:122` | أخرى | سعر التوصيل من الفئات المعتمدة لإدارة الشحن، وليس تخمين المسافة. صلاحية الفئة للعنوان والرسوم النهائية تُراجع في السلة. رسوم العميل ليست عمولة شركة التوصيل، ولا | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 548 | `app/lib/modules/assistant/infrastructure/assistant_commerce_knowledge.dart:140` | أخرى | الموافقات تحتاج مراجعة مخوّلة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 549 | `app/lib/modules/assistant/infrastructure/assistant_commerce_knowledge.dart:141` | أخرى | لن أعتمد طلبًا أو دفعة من المحادثة. صاحب الصلاحية يفتح شاشة الموافقات ويراجع المستند ثم يؤكد صراحةً. تغيير شخصية المساعد لا يمنح صلاحية موافقة. للحالات غير المخ | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 550 | `app/lib/modules/assistant/infrastructure/assistant_personal_statement.dart:38` | أخرى | لا يوجد سجل عميل موثق مرتبط بهوية حسابك في هذه الشركة. لا يكفي تشابه الاسم أو الهاتف. راجع المالية لربط الحساب وفق إجراء معتمد؛ لن أعرض كشف عميل آخر أو أمنحك صل | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 551 | `app/lib/modules/assistant/infrastructure/assistant_product_knowledge.dart:47` | أخرى | السعر: راجع بطاقة المنتج. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 552 | `app/lib/modules/assistant/infrastructure/assistant_product_knowledge.dart:59` | أخرى | السعر المسجل: $amount $currency؛ راجع بطاقة المنتج للتخفيض والتوفر. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 553 | `app/lib/modules/assistant/presentation/assistant_avatar.dart:60` | أخرى | تنبيه | إبقاء | — · تحذير مالي/قانوني/أمني أو حالة — يبقى |
| 554 | `app/lib/modules/assistant/presentation/assistant_chat_widgets.dart:202` | أخرى | فتح شاشة الموافقات للمراجعة فقط | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 555 | `app/lib/modules/assistant/presentation/assistant_chat_widgets.dart:256` | أخرى | اقتراح معلومة للمراجعة | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 556 | `app/lib/modules/assistant/presentation/assistant_floating_dock.dart:265` | أخرى | انقر للفتح، اسحب لأي اتجاه لنقله، أو اضغط مطولاً للخيارات | حذف | يُحذف · نص تعليمي زائد (خارج النطاق المصنَّف أ/ب) |
| 557 | `app/lib/modules/assistant/presentation/local_assistant_admin.dart:68` | أخرى | لم يُعتمد الحفظ؛ راجع السياق والصلاحيات وحدود الحقول. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 558 | `app/lib/modules/assistant/presentation/local_assistant_admin.dart:139` | أخرى | الأسئلة الشائعة — تُراجع المسودات قبل نشرها | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 559 | `app/lib/modules/assistant/presentation/local_assistant_chat.dart:250` | أخرى | حُفظ اقتراحك للمراجعة قبل نشره. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 560 | `app/lib/modules/assistant/presentation/local_assistant_chat.dart:255` | أخرى | تعذر حفظ المسودة؛ راجع السياق والصلاحية. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 561 | `app/lib/modules/assistant/presentation/local_assistant_chat.dart:281` | أخرى | ستُفتح الصفحة للاطلاع. لن يتم إرسال طلب أو تأكيد دفعة؛ راجع التفاصيل وأكّد الإجراء من صفحته. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 562 | `app/lib/modules/assistant/presentation/local_assistant_chat.dart:417` | أخرى | اختر سؤالًا مقترحًا أو اكتب اسم الصنف أو رمزه مباشرةً. الاقتراح يملأ الحقل فقط؛ الإرسال باختيارك. | حذف | يُحذف · نص تعليمي زائد (خارج النطاق المصنَّف أ/ب) |
| 563 | `app/lib/modules/messaging/presentation/messaging_dialogs.dart:97` | أ | اختر جهة واحدة. لن تُشارك محادثتك مع المساعد أو أي كشف حساب تلقائيًا. | إبقاء | — · تحذير مالي/قانوني/أمني أو حالة — يبقى |
| 564 | `app/lib/modules/messaging/presentation/messaging_dialogs.dart:176` | أ | اختر مستخدمًا مسجلًا في الشركة لنشره جهة تواصل. الرقم اختياري للعرض فقط؛ لا ينشئ حسابًا ولا يفتح واتساب. | حذف | يُحذف · نص تعليمي زائد خارج الحقول (فئة أ) |
| 565 | `app/lib/modules/messaging/presentation/messaging_scope_gate.dart:44` | أ | المحادثات غير متاحة الآن. راجع حالة الجلسة والصيانة ومراجعة الاستعادة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 566 | `app/lib/modules/messaging/presentation/messaging_scope_gate.dart:53` | أ | اختر شركة مخوّلة لهذا الحساب لفتح المحادثات. | حذف | يُحذف · نص تعليمي زائد خارج الحقول (فئة أ) |
| 567 | `app/lib/modules/messaging/presentation/messaging_screen.dart:112` | أ | تعذر فتح محادثات هذا الجهاز. راجع صلاحيتك ثم حدّث الصفحة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |
| 568 | `app/lib/modules/messaging/presentation/messaging_screen.dart:362` | أ | لم تُنشر جهة خدمة عملاء مطابقة بعد. يمكنك سؤال المساعد أو مراجعة مسؤول الشركة. | إبقاء | — · رسالة خطأ/متطلب إضافة — لا تُمسّ |

## 3. جدول الهيدر (AppBar)

| الشاشة | الاسم الحالي | كلمات | المختصر | السبب |
|---|---|---|---|---|
| `app/lib/features/account/company_archive_startup.dart:115` | استرداد شركة قبل التهيئة | 4 | → مؤجَّل R92 (≤3 كلمات) | >3 كلمات — اختصار مطلوب |
| `app/lib/features/account/currency_settings_screen.dart:101` | العملة الوظيفية وأسعار الصرف | 4 | → مؤجَّل R92 (≤3 كلمات) | مسار محصَّن — لا تعديل |
| `app/lib/features/search/search_screen.dart:194` | البحث الشامل — محلي | 4 | → مؤجَّل R92 (≤3 كلمات) | >3 كلمات — اختصار مطلوب |
| `app/lib/features/account/tax_policy_screen.dart:165` | إعدادات ضريبة المبيعات | 3 | إعدادات ضريبة المبيعات | ≤3 كلمات — مطابق |
| `app/lib/features/accounting/manual_sales_screen.dart:110` | فواتير المبيعات الإدارية | 3 | فواتير المبيعات الإدارية | ≤3 كلمات — مطابق |
| `app/lib/features/catalog/storefront_admin_screen.dart:191` | هوية المتجر والإعلانات | 3 | هوية المتجر والإعلانات | مسار محصَّن — لا تعديل |
| `app/lib/features/purchasing/purchase_invoice_detail_screen.dart:31` | تفاصيل فاتورة المشتريات | 3 | تفاصيل فاتورة المشتريات | ≤3 كلمات — مطابق |
| `app/lib/features/account/company_profile_screen.dart:182` | ملف الشركة | 2 | ملف الشركة | ≤3 كلمات — مطابق |
| `app/lib/features/account/local_data_management_screen.dart:74` | البيانات المحلية | 2 | البيانات المحلية | ≤3 كلمات — مطابق |
| `app/lib/features/accounting/chart_of_accounts_screen.dart:31` | شجرة الحسابات | 2 | شجرة الحسابات | ≤3 كلمات — مطابق |
| `app/lib/features/accounting/journal_entries_screen.dart:43` | القيود اليومية | 2 | القيود اليومية | ≤3 كلمات — مطابق |
| `app/lib/features/accounting/receipt_voucher_screen.dart:50` | سندات القبض | 2 | سندات القبض | ≤3 كلمات — مطابق |
| `app/lib/features/catalog/amazon/catalog_editor_screen.dart:141` | محرر الكتالوج | 2 | محرر الكتالوج | مسار محصَّن — لا تعديل |
| `app/lib/features/catalog/amazon/product_type_browser.dart:35` | أنواع المنتجات | 2 | أنواع المنتجات | مسار محصَّن — لا تعديل |
| `app/lib/features/catalog/store_screen.dart:147` | Yemen fast | 2 | Yemen fast | مسار محصَّن — لا تعديل |
| `app/lib/features/company/company_categories_screen.dart:176` | تصنيفات الشركة | 2 | تصنيفات الشركة | ≤3 كلمات — مطابق |
| `app/lib/features/customers/customer_registration_screen.dart:17` | تسجيل عميل | 2 | تسجيل عميل | ≤3 كلمات — مطابق |
| `app/lib/features/orders/customer_receipt_screen.dart:160` | الاستلام النهائي | 2 | الاستلام النهائي | ≤3 كلمات — مطابق |
| `app/lib/features/orders/order_tracking_screen.dart:16` | تتبع الطلب | 2 | تتبع الطلب | ≤3 كلمات — مطابق |
| `app/lib/features/shipping/delivery_categories_screen.dart:47` | فئات التوصيل | 2 | فئات التوصيل | ≤3 كلمات — مطابق |
| `app/lib/features/shipping/shipment_tracking_screen.dart:120` | الشحن والتوصيل | 2 | الشحن والتوصيل | ≤3 كلمات — مطابق |
| `app/lib/features/store_engine/store_reports_screen.dart:26` | تقارير المتجر | 2 | تقارير المتجر | ≤3 كلمات — مطابق |
| `app/lib/features/catalog/catalog_hub_screen.dart:61` | الكتالوج | 1 | الكتالوج | مسار محصَّن — لا تعديل |
| `app/lib/features/reports/reports_hub_screen.dart:115` | التقارير | 1 | التقارير | ≤3 كلمات — مطابق |
| `app/lib/modules/messaging/presentation/messaging_screen.dart:24` | المحادثات | 1 | المحادثات | ≤3 كلمات — مطابق |

## 4. جدول المشتريات/المستودعات (تلميحات مقترحة)

| الحقل | تلميح مقترح | السبب |
|---|---|---|
| سعر الصرف (مشتريات) | مثال: 1 | حقل رقمي بلا مثال |
| كمية السطر | مثال: 10 | غموض الوحدة/العدد |
| رقم فاتورة المورد | رقم الفاتورة | غموض الصيغة |
| تاريخ الاستلام | تاريخ الاستلام | صيغة التاريخ غير محدّدة |
| مرجع السند | مرجع السند | حقل حرّ بلا مثال |
| ملاحظة السطر | ملاحظة | اختياري — غموض |
| الخصم | SAR | عملة/مبلغ |
| هامش الربح | % | وحدة القيمة |

> **ملاحظة تنفيذية:** تسجيل الدخول (`sign_in_screen.dart`) لا يحوي نصًّا تعليميًا خارج الحقول — نصوصه تسميات أزرار وحقول فقط (`استخدم البصمة` نصّ زر، `helperText: strings.isArabic` = تسمية لغة داخل الحقل).
