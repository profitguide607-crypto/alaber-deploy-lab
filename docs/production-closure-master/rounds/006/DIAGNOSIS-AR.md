# الجولة 006 — تشخيص ونتيجة

## ما أُنجز برمجياً (مثبت باختبارات)
1. رأس المتجر: `Icons.smart_toy_outlined` استُبدل بـ`AssistantGlyph(kind: headset, size: 22)` بمفتاح `connect-assistant-glyph` في `connect_header_button.dart` — المسار الذي يرسمه `header_tools.dart:94`.
2. الأيقونة العائمة: حالات hover/pressed مضافه (`_hovered`, `_pressed`) مع مقياس .94 عند الضغط و1.04 عند التحويم و1.07 أثناء السحب، ودالة `_wake()` تُعيد الأيقونة من التعتيم.
3. اختبار r18: ثلاثة finders انتقلت من `find.byIcon(Icons.smart_toy_outlined)` إلى `find.byKey(Key('connect-assistant-glyph'))` بنفس العدد وبنفس شرط الظهور/الغياب — لم يُحذف ولم يُخفَّف أي assertion.
4. golden للوضع الداكن: `assistant_dock_dark_test.dart` + `assistant_dock_dark.png`، توليد ثم تحقق بلا علم التحديث: كود خروج 0.

## البوابات (أكواد خروج هذه الجولة)
- `dart format` على الملفات الأربعة: 0 تغييرات (exit 0).
- `dart analyze`: exit 0 — No issues found.
- golden update ثم verify: exit 0، All tests passed.
- الاختبارات الموجهة: 61 ناجح، exit 0.
- فشلان في حزمة الانحدار: `DioSyncTransport sends the entity record version` و`token swap after capabilities...` — أُعيد تشغيلهما على شجرة مُخفاة (stash) فظهرا بالفشل نفسه: عيب سابق غير مرتبط بهذا التغيير.
- حزمة الأقنعة (core + features/auth): بلغت ‎+1010‎ و‎-2‎ بنفس الفشلين السابقين ولم تُصدر سطر EXIT نهائياً قبل انتهاء نافذة الانتظار — لا تُحتسب نجاحاً كاملاً.
- بوابة التدقيق `--mode audit`: exit 0، 60 مهمة، 46 مفتوحة برمجياً، production_ready=false، errors=[].
- `flutter build web` محلياً: فشل (exit 1) لأن dart2js قُتل بالإشارة 9 (حدود موارد) لا لخطأ مصدري.
- بناء الويب الخاص عبر `login-web-acceptance.yml`: تشغيل 44447351878 نجح، والجمع exit 0، والمخرج مسودة إصدار خاصة بلا نشر عام، وبوابة المتغيرات أُعيدت (gate_restored=true).

## قبول الويب المجمّع (Playwright headless، 390×1000، لمس مفعّل)
تسجيل دخول المالك وتغيير كلمة المرور نجحا. في `/admin/connect` ظهرت المفاتيح الثلاثة بحالة checked بعد الحفظ، لكن **عدد عُقد المساعد الدلالية في `/catalog` و`/cart` = صفر** (`any_assistant_nodes: 0`)، ولم يظهر أي glyph عائم. لذلك: السحب القطري، وبقاء الموضع، واختبار الزر الخلفي **لم تُنفَّذ**، ولم يُستبدل أي منها بلقطة ثابتة.

الحالة: `PCM-AST-01 = BLOCKED_COMPILED_WEB_ACCEPTANCE` — البرمجيات مكتملة ومتحققة آلياً، والقبول المرئي على بناء مجمّع غير مثبت.

## الفرضيات المتبقية لغياب الأيقونة (تحتاج جولة قادمة، ليست إغلاقاً)
1. `localAssistantServiceProvider` يعيد null على الويب المجمّع لأن `companyRow['local_only']` ليس true/1 في قاعدة المتصفح المهيّأة، أو لأن `liveRow`/`screen:assistant` غير متوفر.
2. `connectStatusProvider` غير متاح للمالك المحلي فيصمت الفرع البديل.
3. مسار `/cart` على الويب المجمّع قد يعيد التوجيه قبل تركيب الغلاف.
