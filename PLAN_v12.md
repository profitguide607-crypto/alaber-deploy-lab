# خطة وسجل مهام — AlABER v12

## السبب الجذري للشاشة السوداء
1. `flutter_service_worker.js` قديم يخدم حزمة JS بائدة + كاش `flutter_bootstrap`.
2. غياب `200.html` فلا يوجد مسار احتياطي للتوجيه.
3. لا شيء يُرسم قبل تحميل `canvaskit.wasm` (7.2MB) و`main.dart.js` (8.0MB) → إطار أول بعد 15-21 ث.
### الإصلاح
- `web/index.html` أُعيد بناؤه: شاشة `#alaber-splash` عربية تُزال على `flutter-first-frame`، إلغاء تسجيل Service Worker، `preload` للحزمة.
- `--pwa-strategy=none` (حذف SW) + توليد `200.html`.
## بيانات تجريبية
- تُحمّل من `../seed/demo_catalog.json` (غير متتبَّع في git) عبر build flag `--dart-define=DEMO_SEED=true` فقط.
- كتالوج العابر: 13 صنفاً، سعر 1000 ر.ي، تكلفة 700، مخزون 1000 لكل صنف.
- لا بيانات تجريبية مكتوبة في الكود (grep).
## المتبقي
- إنشاء عملاء/فواتير/سندات من داخل الواجهة (الملف XLSX مرجع للحركة الفعلية).
- بناء APK مؤجل حتى إغلاق الفجوات.
