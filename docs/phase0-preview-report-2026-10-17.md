# تقرير المرحلة 0 — بيئة التطوير والمعاينة — 2026-10-17

## النتيجة

**مغلقة محلياً، مع استثناء Android موثق؛ غير مطروحة للإنتاج.** جرى فحص المصدر، إعداد البيئة، بناء Web، تشغيل API/Flutter Web على قاعدة التطوير الموجودة، معاينة Desktop وMobile، اختبار مسار إداري محمي، ثم تعديل البيانات الوصفية الافتراضية للهوية. لم تُحذف أو تُستبدل أي وظيفة أو شاشة أو مكوّن. التعديلات مقتصرة على اسم العرض ووصفه، تقارير المرحلة، ولقطتي الشاشة.

## الدليل قبل التعديل

- المستودع: الفرع `main`، خط الأساس `c576493f611fffef27552dbdfe2a13b0d154e6dc`.
- Node `22.13.0` وFlutter `3.47.7` متاحان. لا `ANDROID_HOME`/`ANDROID_SDK_ROOT` ولا `adb` في البيئة، ولم يثبت وجود emulator/AVD؛ لذلك لا يمكن تنفيذ APK أو install/launch smoke محلياً.
- قاعدة التطوير السابقة `.local/alaber-dev.sqlite` استُخدمت كما هي، وفُحصت أولاً read-only: `integrity_check=ok`، 0 مخالفات foreign-key، 32 ترحيلاً، وعدد فواتير المبيعات ودفعات الموردين وأوامر الشراء المسجل صفر. لم يُنشأ seed أو سجل تجاري تجريبي، ولم تُستخدم هذه القاعدة لتقرير أرصدة أعمال فعلية.
- قبل تغيير metadata نجحت `scripts/dev-bootstrap.sh`، وأنشأ `.local` بوضع `0700` و`dev.env` بوضع `0600`؛ فحُوّل مسار قاعدة البيانات المحلية إلى الملف الموجود السابق قبل تشغيل API كي لا تنشأ قاعدة موازية. نجح Flutter analyze، و38 اختباراً، وWeb release build.

## التنفيذ والدليل المرئي

- API build نجح. `/v1/health` أعاد `status=ok` وقاعدة `sqlite`. مسارات `/v1/catalog/companies` و`/v1/catalog/products?limit=1` و`/v1/catalog/brands` أعادت HTTP 200. رجع الكتالوج فارغاً كما هو متوقع من قاعدة بلا بيانات.
- عُرض إصدار Web المبني بواسطة Chromium/Web release على شاشة `1440×1000` وعلى الهاتف `390×844`. أظهرت الشاشة RTL/العربية، بحث الكتالوج، اختيار المتجر، تصنيفات، حالة فارغة مفهومة، والتنقل المتجاوب. لا تعد اللقطات اختبار جميع routes أو قارئ الشاشة أو browser matrix.
- تم اختبار `/#/admin/reports` بلا جلسة؛ أعاد التطبيق توجيه المستخدم إلى `/#/sign-in` بدلاً من كشف لوحة محمية.
- أول محاولة على static origin `127.0.0.1:5180` لم تمر CORS، كما أن تشغيل Chromium بلا WebGL أظهر بياضاً. عُزلت هاتان المشكلتان في بيئة الاختبار: أُعيد التشغيل على `localhost:5173` المسموح به وفعّلت SwiftShader، وبعدها رُسمت واجهة Web release بشكل صحيح. لم يتطلب ذلك تغيير سياسة CORS أو منطق المنتج.
- الدليل البصري محفوظ في [`alaber-preview-desktop-2026-10-17.png`](alaber-preview-desktop-2026-10-17.png) و[`alaber-preview-mobile-2026-10-17.png`](alaber-preview-mobile-2026-10-17.png).

## التغييرات فقط

1. `app/web/index.html`: اسم المستند واسم إضافة Apple ووصف المنتج أصبحت `AlABER` بدلاً من `app`/نص مشروع Flutter الافتراضي.
2. `app/web/manifest.json`: اسم التطبيق وshort name والوصف أصبحت AlABER. لم تُعدّل الأيقونات أو start URL أو الألوان.
3. `app/android/app/src/main/AndroidManifest.xml`: Android launcher label أصبح `AlABER`؛ لم يتغير `applicationId` أو التوقيع أو الأذونات.
4. أضيفت خطة التنفيذ، سجل الجرد وتقارير المعاينة واللقطات، دون تعديل خدمات أو مخطط قاعدة البيانات أو شاشات الأعمال.

## إعادة التحقق بعد التغيير

- `python3 -m json.tool app/web/manifest.json`: ناجح.
- فحص XML لـ`AndroidManifest.xml`: صحيح تركيبياً؛ **ليس بديلاً عن APK build**.
- `flutter analyze`: بلا ملاحظات.
- `flutter test`: 38/38 ناجحة.
- `flutter build web --release`: ناجح، `app/build/web/index.html` يظهر `<title>AlABER</title>`، وعرض Web release بعد التغيير ناجح على Desktop وMobile.
- `scripts/dev-check.sh --flutter-only --android`: analyze/tests/Web نجحت، ثم توقّف Android عمداً برسالة `Android SDK is not configured` وكود 2 متوقع. لم نخفِ هذا الاستثناء.

## ما لم يثبت بعد وما لا تدعيه هذه المرحلة

لا APK أو تشغيل على جهاز Android، ولا توقيع Release keystore، ولا iOS، ولا اختبارات widget/golden أو route matrix كاملة، ولا بيئة staging/بيانات مكتملة. اسم launcher لم يثبت على جهاز لأن SDK غائب. تم فحص viewportين فقط وبحالة قاعدة فارغة. لم تفتح/تختبر موصلات خارجية ولم تتغير بيانات الإنتاج. هذه المرحلة تؤهل محلياً لمتابعة التطوير، لا لإعلان إطلاق أو اكتمال المنتج.

## بوابة الانتقال

نُشرت هذه المرحلة على `origin/main` بالالتزام `6fb05ac8a0b0425af677d472d62054a9e1aefebe`.
نجح Quality [`39058383050`](https://github.com/goodlooking3/AlABER-and-15.10.20206-2026-10-17/actions/runs/39058383050) وFlutter Build [`39058383079`](https://github.com/goodlooking3/AlABER-and-15.10.20206-2026-10-17/actions/runs/39058383079) على SHA نفسه؛ وشمل ذلك Flutter analyze/test/Web وAPK build. لم ينتج رفع artifact ملف APK قابلاً للتسليم، لذا لا يُدعى توفر APK للمستخدم.
اجتازت بوابة المرحلة 0 ما تسمح به البيئة، ويمكن بدء المرحلة 1. لا تنشأ قاعدة أعمال موازية أو Offline write أثناء التطوير.
