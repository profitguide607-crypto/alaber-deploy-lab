# ROUND 40-D — BUG_DESCRIPTIVE
في `app/test/core/assistant_repository_company_boundaries_readonly_test.dart` كانت ثلاثة اختبارات توصيفية، لا حراس انحدار للسلوك المرغوب:
- `known Debug finding: failed draft feedback follows persistence and retry duplicates`: `throwsA(debugError)` و`hasLength(i)` يفرضان خطأً وصفاً ثانياً بعد إعادة المحاولة.
- `known Debug finding: review persists despite failure feedback`: `service.review(...)` مع `throwsA(debugError)` يفرض خطأ بعد حفظ قرار المراجعة.
- `known Debug finding: settings persist despite failure feedback`: `service.configure(...)` مع `throwsA(debugError)` يفرض خطأ بعد حفظ الإعدادات.
أُبدلت التوقعات بسلوك نجاح الحفظ والمراجعة والإعدادات، وصف واحد لإعادة نفس معرّف الطلب، وعدم الكتابة بعد سحب الإذن الحي. بقيت اختبارات نطاق الشركة والخصوصية كما هي. إعادة نفس المعرّف متاحة على مستوى الخدمة عند تمريره؛ لا يدّعي هذا الاختبار ربط معرّف طلب ثابت بواجهة المستخدم.
