# R136 — إصلاح جذر: انهيار إقلاع الويب «Incorrect locale information provided»

## الجذر (من تقاطع سجل R135 الحي)
بيئات الاستضافة قد تُمرّر وسم لغة غير صالح BCP-47 عبر `navigator.languages`
(رُصد حياً: `en-US@posix`). محرك Flutter Web يبني `Intl.Locale` لكل مدخل
عند الإقلاع، فيُرمى `RangeError: Incorrect locale information provided`
غير المعالَج (`new Locale` في main.dart.js)، فيتعطل التهيئة:
البداية الباردة عالقة على الـsplash، ونموذج التسجيل لا يظهر مدخلاته،
وجلسة التسجيل لا تُكتب — وهي السبب الأصلي وراء P0/P1 في تدقيق R135 الحي.

## الإصلاح
`app/web/index.html`: حارس `alaber-locale-guard` يُنفّذ قبل أي سكربت تطبيق —
يصفّي `navigator.languages/language` إلى وسوم صالحة فقط (أي وسم صالح يمرّ
كما هو؛ والبديل `en` عند فراغ القائمة). لا يلمس أي إعدادات أخرى.

## فحص الانحدار
سكربت النقر الحي `r136-live-pass` يفشل بصوت عالٍ إذا رُصد أي `pageerror`
أثناء الإقلاع، ويعيد تدفق التسجيل ← الحساب ← المحادثات كاملاً.
