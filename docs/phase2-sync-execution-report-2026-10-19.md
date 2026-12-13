# تقرير تنفيذ المرحلة الثانية — المزامنة وSQLite المحلي

**المرحلة:** تنفيذ النقل online/offline الأساسي وتقوية outbox  
**الحالة:** تنفيذ برمجي مكتمل جزئياً، والتحقق التنفيذي Flutter متوقف على توفر Flutter SDK/runner.

## التغييرات المنفذة

1. إضافة `DioSyncTransport` لربط Flutter بـ`/sync/push` و`/sync/pull` وترجمة accepted/conflict/error.
2. إضافة `syncEngineProvider` و`syncRuntimeProvider` وربطهما بشجرة التطبيق.
3. تشغيل المزامنة عند تسجيل الدخول، cold start، وبعدها دورياً كل 30 ثانية، مع منع التشغيل المتوازي.
4. جعل فحص التعارض مع العمليات المحلية شاملاً بدلاً من نافذة `batchSize*4`.
5. إضافة recovery تلقائي يعيد عمليات `sending` إلى `pending` عند فتح SQLite.
6. جعل تحديث الكيان وإضافة outbox داخل `BEGIN IMMEDIATE` واحدة.
7. إضافة دعم server-side لكيانات `address` و`cart_line` و`order` عبر `CommerceSyncApplier`.
8. إضافة migration `036_sync_company_scope` لإضافة company scope وفهارس لجداول sync.
9. تغيير `SyncService.pull` لاستخدام `company_id` العلائقي بدلاً من استخراج الشركة من JSON.
10. إضافة company scope إلى أحداث المزامنة وidempotency وconflict resolutions.
11. إضافة `idempotency_key` إلى نموذج الطلب المحلي حتى يمكن إكمال checkout بعد الاتصال.
12. إضافة شريط مرئي موطّن يعرض pending/failed/up-to-date ويوفر زر `Sync now`.

## التحقق المنفذ

```text
npm run build: exit 0
npm run lint: exit 0
npm test: 114 tests, 114 pass, 0 fail
```

## الفجوات المكتشفة أثناء التنفيذ

1. Flutter/Dart غير مثبتين في بيئة التنفيذ؛ لم يمكن إثبات compile/analyze/test/build أو تشغيل transport على جهاز فعلي.
2. تمت إضافة شريط pending/failed/up-to-date وزر manual sync، لكن تحقق Flutter البصري والتفاعل الفعلي ما زال غير قابل للتنفيذ دون SDK/runner.
3. transaction domain mutation + sync event ما زالت بحاجة إلى UnitOfWork/transaction handle واحد؛ خدمات المجال الحالية تملك حدود معاملات مستقلة.
4. migration `036` تضيف company scope nullable لتكون forward-compatible؛ يجب تنفيذ backfill/NOT NULL أو قيود مكافئة بعد drill بيانات staging.
5. retry/backoff/dead-letter وconflict resolution الفعلي حسب المجال لم تُغلق بعد.

## قرار المرحلة

- بوابة الخادم: **PASS**.
- online sync code path: **IMPLEMENTED / NOT DEVICE-VERIFIED**.
- offline SQLite atomicity/recovery: **IMPLEMENTED / NOT FLUTTER-VERIFIED**.
- إعلان أن التطبيق يعمل 100% في الحالتين: **غير مسموح بعد** حتى يتوفر Flutter runner وتنجح اختبارات runtime وUX.
