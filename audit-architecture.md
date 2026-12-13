# تقرير تدقيق العمارة وجودة الكود

**المستودع:** `/home/ubuntu/audit-project`  
**المحور:** العمارة وجودة الكود فقط (Flutter + NestJS)  
**تاريخ الفحص:** 2026-10-19  
**المراجع:** مراجع جودة برمجيات مستقل  
**الحالة:** لم يُعدّل كود الإنتاج. تم تثبيت تبعيات الخادم من ملفات القفل فقط عبر `npm ci --ignore-scripts` داخل `server/` لتشغيل الفحوصات.

## 1. الحكم التنفيذي

- **الدرجة:** **4.0/10**
- **بوابة الإصدار:** **FAIL**
- **السبب المباشر:** مجموعة اختبارات الخادم ليست خضراء: `npm test` شغّل 102 اختباراً، نجح 93 وفشل 9. الفشل يشمل اختبارات API/العزل، اتساق الهجرات، واستعادة النسخ الاحتياطية. كذلك لا توجد أداة Flutter/Dart في بيئة الفحص، لذلك لا يمكن إثبات سلامة Flutter أو اختبارات الواجهة.
- **لا يوجد P0 وظيفي مُثبت يدل وحده على فقدان بيانات في الإنتاج من قراءة المصدر فقط**؛ لكن فشل بوابة الاختبار الحالي مانع لإطلاق نسخة يُدّعى أنها اجتازت التحقق. لذلك صُنّفت حالة الاختبارات الفاشلة كـ **P0 مانع للإطلاق**، وصُنّفت فجوة Flutter غير القابلة للتحقق كـ **P1** إلى أن تُنفّذ على بيئة Flutter رسمية.

## 2. النطاق والمنهج

تم فحص الملفات الفعلية في:

- `app/lib/**`, `app/test/**`, `app/pubspec.yaml`, `app/analysis_options.yaml`
- `server/src/**`, `server/test/**`, `server/package.json`, `server/tsconfig*.json`
- `.github/**`, `scripts/**`, وملفات القفل والتوثيق ذات الصلة

الأوامر الآمنة المنفذة:

```text
npm ci --ignore-scripts --no-audit --no-fund                 # نجح
npm run lint                                                 # RC=0
npm test                                                     # 102 tests: 93 pass, 9 fail
python3 scripts/check-line-limits.py                        # RC=0; 5 warnings
flutter --version; dart --version                            # غير متاحان
flutter analyze                                             # لم يُنفذ: flutter: command not found
```

## 3. نقاط القوة المرصودة

1. **تقسيم NestJS إلى مجالات واضحة مبدئياً:** `auth`, `catalog`, `commerce`, `accounting`, `marketplace`, `purchasing`, `sync`، مع وحدات وـcontrollers مستقلة في `server/src/**`.
2. **TypeScript strict مفعّل:** `server/tsconfig.json:15` (`"strict": true`). ونجح `npm run lint` بعد تثبيت التبعيات من القفل.
3. **حد أدنى جيد من حماية حدود HTTP:** `server/src/main.ts:21-23` يفعّل prefix و`ValidationPipe({ whitelist: true, transform: true })`، مع إعداد Fastify في `server/src/main.ts:15-18`.
4. **الهجرات مركزية وموقعة بالـchecksum ومغلقة داخل معاملات:** `server/src/database.service.ts:96-123` ينشئ `schema_migrations`، يتحقق من checksum، وينفذ كل migration داخل `BEGIN IMMEDIATE`/`COMMIT`.
5. **وجود طبقة Repository وoffline cache في Flutter**، بدلاً من وضع كل الطلبات داخل widgets؛ مثال `app/lib/features/catalog/catalog_repository.dart` و`app/lib/features/cart/commerce_repository.dart`.
6. **لا يوجد ملف مصدر يتجاوز 500 سطر بحسب الأداة الحالية**، لكن توجد 5 تحذيرات صيانة عند 400–499 سطراً؛ أي أن حد المنع يعمل، لكنه لا يعالج التجميع المفرط وحده.

## 4. الفجوات المصنفة

### P0 — مانعة للإطلاق

#### P0-01 — اختبار الخادم غير أخضر (مثبت)

**الأثر:** لا يمكن تمرير بوابة الإصدار أو الادعاء بأن النسخة المتحققة سليمة. الفشل في اختبارات الهجرة/النسخ الاحتياطي يلامس التشغيل والاستعادة، وليس مجرد اختبار واجهة.

**الأدلة:**

- الأمر: `npm test` بعد `npm ci --ignore-scripts`.
- النتيجة: `1..102`, `# pass 93`, `# fail 9`, `# cancelled 0`.
- الاختبارات الفاشلة: `test/api.test.mjs`، اختبار الاحتفاظ المشفر، اختبار backup/restore، `test/company-scoped-api.test.mjs`، `applies all migrations and safely reruns them`، `records migration checksums and uses one central schema`، والاختبارات 98–100 الخاصة بالاستعادة.
- `server/test/restore.test.mjs:56-67` و`:83-98` و`:111-133` تتوقع 34 migration، بينما النتيجة الفعلية 35؛ الرسالة المتكررة: `35 !== 34`.

**قرار الإغلاق:** يمنع الإصدار حتى تُحسم مصفوفة الهجرات/fixtures وتعود كل اختبارات الخادم إلى الأخضر، مع إعادة تشغيل الاختبارات من بيئة نظيفة.

### P1 — عالية

#### P1-01 — Flutter غير قابل للتحقق في بيئة التدقيق الحالية (غير قابل للتحقق، وليس فشلاً مثبتاً)

**الأثر:** لا يوجد دليل قابل لإعادة الإنتاج على `flutter analyze`, `flutter test`, أو build Web/Android لهذه النسخة. هذا يمنع اعتماد جودة العمارة كاملة، خصوصاً مع offline/sync وRTL.

**الأدلة:**

- الأمر: `flutter --version` و`dart --version`؛ النتيجة: `command not found`.
- الأمر: `flutter analyze`؛ النتيجة: `flutter: command not found`.
- `app/analysis_options.yaml` يتضمن `flutter_lints`، لكن وجود الإعداد لا يثبت نجاح التحليل.
- `app/test/` موجود، لكن لم يُشغّل بسبب غياب SDK؛ لذلك لا أعدّ أي defect Flutter مثبتاً من الاختبار.

**قرار الإغلاق:** تشغيل pipeline رسمي يحتوي Flutter/Dart وChromium عند الحاجة، ثم حفظ نتائج `flutter analyze`, `flutter test`, `flutter build web --release` ومعاينة RTL/LTR. لا تُستبدل هذه النتيجة بتوثيق قديم.

#### P1-02 — انجراف عقد الهجرات والاختبارات/أدوات الاستعادة (مثبت)

**الأثر:** اختلاف العدد المتوقع للهجرات يجعل اختبارات database/restore تفشل، ويشير إلى أن عقد schema ليست محدثة بشكل ذري عبر المصدر والاختبارات والأدوات.

**الأدلة:**

- `server/src/database.service.ts:24-79` يسجل `035_sync_transport` ضمن `MIGRATIONS`، و`:104-117` يطبّق القائمة ويسجل checksum.
- اختبارات `server/test/restore.test.mjs:56-67`, `:83-98`, `:111-133` تتوقع القائمة القديمة التي تنتهي بـ `034_manual_shipments`.
- الفشل الفعلي: `35 !== 34` في الاختبارات 66 و68 و98 و99 و100.

**قرار الإغلاق:** تعريف مصدر واحد لتعداد/إصدار schema، تحديث fixtures وrestore contract في commit واحد، وإضافة اختبار يحافظ على تطابق migration registry وbackup metadata والاختبارات.

#### P1-03 — اقتران قوي بطبقة SQLite وتسرب مسؤوليات المجال (مثبت)

**الأثر:** معظم منطق المجال يعتمد مباشرة على `DatabaseService` ويكتب SQL الخام داخله. هذا يزيد كلفة التغيير، يصعّب اختبار قواعد المجال بمعزل عن SQLite، ويجعل حدود المعاملات/العزل غير موحدة بين المجالات.

**الأدلة:**

- `server/src/database.service.ts:82-93` يملك اتصال SQLite واحداً ويُشغّل الهجرات في constructor.
- 22 خدمة تقريباً تستورد `DatabaseService` مباشرة، منها `server/src/accounting/accounting.service.ts`, `commerce/commerce.service.ts`, `purchasing/purchase-order.service.ts`, `marketplace/*`, `catalog/*`, `auth/auth.service.ts`, `sync/sync.service.ts`.
- أحجام ومسؤوليات كبيرة: `server/src/commerce/commerce.service.ts` = 443 سطراً، `server/src/accounting/accounting.service.ts` = 407، `server/src/connect/alaber-connect.service.ts` = 353، و`server/src/accounting/financial-reporting.service.ts` يجمع سياقات وتقارير وتحويل عملات في خدمة واحدة (`:12-55`).
- مثال على معاملات محلية مكررة بدلاً من abstraction موحد: `server/src/purchasing/purchase-order.service.ts:241-244`.

**قرار الإغلاق:** فصل repositories/query modules عن domain application services، توحيد `UnitOfWork`/transaction boundary، ومنع استيراد DatabaseService مباشرة من controllers أو services التي لا تحتاج SQL.

#### P1-04 — خطر محتمل في فحص التعارض أثناء pull في SyncEngine (محتمل، غير مثبت تشغيلياً)

**الأثر المحتمل:** قد يُعتبر pull آمناً رغم وجود عملية محلية معلقة إذا كانت العملية المطابقة خارج نافذة الفحص المحدودة، فيُطبق remote فوق حالة محلية.

**الأدلة:**

- `app/lib/core/sync/sync_engine.dart:96-101` يفحص `pendingSyncOperations(limit: batchSize * 4)` فقط عند مقارنة كل كيان pulled.
- نفس الملف `:39-49` يرسل دفعة `batchSize` فقط، بينما pull قد يعيد مجموعة أخرى. لا يوجد في هذه الطبقة دليل على أن البحث عن pending يتم paging حتى النهاية.
- `server/src/sync/sync.service.ts:14-89` يفرض حدود payload ويعالج idempotency/conflicts، لكن ذلك لا يثبت أن client-side bounded scan يغطي جميع العمليات المحلية.

**التحقق المطلوب:** اختبار تكاملي يولد أكثر من `batchSize*4` عملية معلقة مع كيان مطابق في آخر الصفحة، ويثبت أن remote لا يكتب فوق local pending.

### P2 — متوسطة

#### P2-01 — Repository في Flutter يجمع النقل، التخزين المؤقت، offline fallback، وqueue mutations (مثبت)

**الأثر:** صعوبة فصل أخطاء الشبكة عن أخطاء cache، تكرار قواعد offline، وصعوبة تبديل API أو استراتيجية التخزين.

**الأدلة:**

- `app/lib/features/catalog/catalog_repository.dart:160-220` ينفذ Dio، يحفظ في `LocalDatabase`، ثم يطبق fallback/فلترة/paging محلياً في نفس method.
- `app/lib/features/cart/commerce_repository.dart:151-199` يجمع HTTP وlocal persistence وqueueing للعملية عند offline.
- `app/lib/core/networking/api_client.dart:33-45` يحول `response.data` إلى `T` عبر cast عام، فلا توجد طبقة decode/contract typed مركزية.

**الإصلاح:** فصل `RemoteDataSource`, `LocalDataSource`, و`Repository`، وتعريف DTO/model typed، مع سياسة offline موحدة قابلة للاختبار.

#### P2-02 — شاشات Flutter كبيرة وتحتوي orchestration وإدارة نموذج كثيرة (مثبت)

**الأثر:** ارتفاع التعقيد المحلي واحتمال regressions في الواجهة، خصوصاً في شاشة إعدادات التكامل.

**الأدلة:**

- `app/lib/features/connect/connect_settings_screen.dart` = 476 سطراً.
- الشاشة نفسها تعرف 12+ `TextEditingController` في `:21-35`، تراقب providers في `:83-93`، وتنفذ save/test orchestration في `:397-460`.
- فحص `python3 scripts/check-line-limits.py` حذر من `connect_settings_screen.dart` (476) و`app_strings.dart` (412).

**الإصلاح:** نقل form state/validation وcommands إلى Notifier/Controller، وتقسيم الشاشة إلى sections صغيرة مع view-model typed.

#### P2-03 — مديرا حزم وقفل متوازيان للخادم (مثبت)

**الأثر:** خطر اختلاف شجرة التبعيات بين CI والمطورين؛ scripts تستخدم npm بينما يوجد أيضاً `pnpm-lock.yaml`.

**الأدلة:**

- وجود `server/package-lock.json` و`server/pnpm-lock.yaml`.
- `server/package.json:scripts` يستخدم `npm run ...`، بينما `docs/sqlite-migrations.md:32-33` يوجه إلى `pnpm install --frozen-lockfile` و`pnpm test`.
- التبعيات الموجودة في القفل تتضمن TypeScript `5.9.3` و`@types/node 22.20.5`، لكن اختيار مدير الحزم غير موحد في المستودع.

**الإصلاح:** اختيار npm أو pnpm رسمياً، حذف lockfile الآخر، إضافة `engines` وCI install command واحد، والتحقق من lockfile في pull request.

#### P2-04 — أنواع غير منضبطة وخرائط ديناميكية في حدود مهمة (مثبت)

**الأثر:** أخطاء shape قد لا تظهر حتى runtime، ويصعب ضمان refactoring آمن.

**الأدلة:**

- `app/lib/core/networking/api_client.dart:33-45` يستخدم `response.data as T` ويفرض الرسائل من `Map` وقت التشغيل.
- `server/src/catalog/catalog-image.service.ts` يحتوي `values:any[]` (ظهر في grep)، و`server/src/sync/sync.dto.ts:101-104` يعيد `value as any[]`.
- عدة خدمات تستخدم `Record<string, unknown>`/`Record<string, number|string>` للبيانات المحاسبية بدلاً من DTOs domain واضحة.

**الإصلاح:** منع `any` في CI، تعريف DTO/result types، واستخدام parsers صريحة عند حدود HTTP/SQLite.

### P3 — منخفضة

#### P3-01 — تحذيرات صيانة قريبة من حد حجم الملف (مثبت)

`python3 scripts/check-line-limits.py` نجح (`RC=0`) لكنه أبلغ 5 تحذيرات: `app_strings.dart` 412، `connect_settings_screen.dart` 476، `accounting.service.ts` 407، `commerce.service.ts` 443، و`server/test/api.test.mjs` 463. لا يوجد ملف >=500 حالياً، لكن الحد الحالي يمنع تجاوزاً شكلياً ولا يعالج تماسك المسؤوليات.

#### P3-02 — تعارض بين توثيق سابق ونتيجة المصدر الحالي (مثبت كدين توثيقي)

بعض تقارير `docs/phase*-report.md` تصف نتائج سابقة مثل 114/114، بينما التشغيل الحالي على commit `4382642` يعطي 93/102. لا أعتبر التقارير دليلاً على فشل إنتاجي، لكنها تزيد خطر اتخاذ قرار release من سجل قديم. يجب ربط كل تقرير بـ commit وlog قابل للتنزيل.

## 5. ملاحظات منطقية عامة

1. **إيجابي:** `server/src/database.service.ts:110` يرفض تعديل migration مطبق إذا تغير checksum، وهو guard جيد ضد drift الصامت.
2. **مخاطرة تصميمية:** `DatabaseService` يشغّل migration في constructor (`:85-93`)، لذلك إنشاء أي service/اختبار يعتمد عليه يحمل side effect لإنشاء/تعديل schema. يفضل فصل `MigrationRunner` عن connection lifecycle في التشغيل والاختبارات.
3. **مخاطرة اختبارية:** اختبارات restore الحالية تعتمد على تعداد migration صريح؛ هذا جيد لاكتشاف drift، لكن يجب أن يتلقى التعداد من contract/version source واحد كي لا يتحول إلى فشل stale كلما أضيفت migration.
4. **ملاحظة إعداد:** Flutter base URL الافتراضي هو `http://localhost:3000/v1` في `app/lib/core/networking/api_client.dart:3-5`. هذا مقبول للتطوير فقط؛ يجب أن يكون production build مرفوضاً أو مضبوطاً صراحة إذا لم يُمرر `API_BASE_URL` الآمن. لم أرفعها إلى P0 لأن سياق build production غير قابل للتحقق هنا.

## 6. خطة الإغلاق التنفيذية المرتبة

### قبل أي إطلاق

1. **P0 / مالك الخادم:** إصلاح فشل الاختبارات التسعة وإعادة تشغيل `npm ci --ignore-scripts && npm run lint && npm test` في بيئة نظيفة؛ معيار القبول 102/102 (أو العدد الجديد الموثق) وRC=0.
2. **P0 / مالك schema وbackup:** حسم هل `035_sync_transport` جزء من الإصدار، ثم تحديث registry/fixtures/restore/backup tests والـmetadata في commit واحد. إضافة اختبار migration count/checksum من المصدر الواحد.
3. **P1 / مالك Flutter/CI:** توفير runner يدعم Flutter/Dart، ثم نشر artifacts لنتائج `flutter analyze`, `flutter test`, `flutter build web --release` ومعاينة RTL/LTR. لا يُقبل status “غير قابل للتحقق” كبوابة ناجحة.
4. **P1 / QA:** إضافة اختبار sync boundary يتجاوز `batchSize*4`، واختبار offline conflict/pull/push على أكثر من صفحة، مع إثبات عدم الكتابة فوق pending local operation.

### بعد فتح البوابة

5. **P1 / معماري الخادم:** استخراج `DatabaseRepository`/query modules و`UnitOfWork`، ثم تفكيك `AccountingService` و`CommerceService` حسب use-case (posting, pricing, checkout, reporting) مع اختبارات domain بدون SQLite.
6. **P2 / فريق Flutter:** تفكيك repositories إلى remote/local/data policy، وتحويل الخرائط الديناميكية إلى DTOs typed، ونقل orchestration من `ConnectSettingsScreen` إلى Notifier/Controller.
7. **P2 / DevEx:** اختيار npm أو pnpm وإزالة lockfile الآخر، ثم توحيد docs وCI وscripts على command واحد.
8. **P2/P3 / جودة مستمرة:** تفعيل lint يمنع `any` غير المبرر، الإبقاء على line-limit check، وإضافة complexity/import-boundary check (مثل dependency-cruiser أو rule مخصص) يمنع استيراد DatabaseService من طبقات العرض.
9. **P3 / توثيق:** كل تقرير قبول يجب أن يتضمن commit SHA، command، exit code، وعدد الاختبارات، مع منع نسخ الأرقام القديمة دون رابط artifact.

## 7. مصفوفة الدرجة

| البعد | الدرجة | المبرر |
|---|---:|---|
| تقسيم المجالات والحدود | 4/10 | وحدات NestJS موجودة، لكن الخدمات تتجاوز الحدود إلى SQLite مباشرة. |
| جودة الكود وقابلية القراءة | 5/10 | strict TypeScript وlint ناجحان، مقابل `any` وخرائط ديناميكية وملفات كبيرة. |
| التعقيد والمسؤوليات | 3/10 | خدمات 407–443 سطراً وشاشات 476 سطراً تجمع orchestration متعدد الأنواع. |
| الاعتماديات وقابلية الاختبار | 4/10 | DI موجود، لكن coupling بقاعدة واحدة وlockfiles متعددان وFlutter غير متحقق. |
| الدين التقني والانضباط | 3/10 | 9 اختبارات فاشلة، migration drift، وتحذيرات صيانة. |
| المنطق العام والمزامنة | 4/10 | توجد guards جيدة، مع خطر محتمل في bounded pending scan وفجوة تحقق Flutter. |
| **المحصلة** | **4.0/10** | **FAIL** حتى إغلاق P0 وP1-01/P1-02. |

## 8. حدود التحقق

- لم أشغّل Flutter analyze/test/build لأن `flutter` و`dart` غير مثبتين في البيئة؛ لا أدعي نجاح Flutter.
- لم أشغّل staging أو production أو اختبارات أداء/تزامن حقيقية.
- لم أعتبر المخاطر المحتملة عيوباً مثبتة؛ كل بند معلّم صراحة بـ **مثبت** أو **محتمل** أو **غير قابل للتحقق**.
- لم أعدّل كود الإنتاج؛ تثبيت `node_modules` كان محلياً ومُهملاً من Git لغرض تشغيل الفحوصات فقط.
