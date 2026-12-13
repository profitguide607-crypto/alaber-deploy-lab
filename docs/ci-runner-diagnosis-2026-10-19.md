# تشخيص عدم تخصيص GitHub-hosted runner — 2026-10-19

## الخلاصة

التشغيل `39174961152` على commit `4a6e60c170b3187613b71fd44801c11b22a4b9be` انتهى قبل أول خطوة في jobَي `server` و`file-size`: `runner_id=0`، `runner_name` فارغ، `steps=[]`، ولا توجد logs. يثبت ذلك أن GitHub لم يسند runner لهذه الوظائف، ولا يثبت فشل الشيفرة أو الاختبارات. لا يمكن استنتاج السبب الداخلي النهائي من بيانات Actions REST المتاحة؛ سجل provisioning لدى GitHub Support وحده قد يحدد ذلك.

## الأدلة من المستودع والحساب

- workflow Quality يستخدم `runs-on: ubuntu-latest` في كلا jobَيه، وليس runner label ذاتياً مخصصاً.
- واجهة API للمستودع أعادت `private=true` و`visibility=private`؛ إعداد Actions أعاد `enabled=true` و`allowed_actions=all`، ولا يوجد self-hosted runner مسجل (`total_count=0`). غياب self-hosted runners طبيعي عند استخدام `ubuntu-latest`، ولا يفسر وحده هذا الفشل.
- تعذّر قراءة usage/billing API لأن الرمز أعاد `403 Resource not accessible by integration`. لذلك لم يتم تأكيد quota أو budget أو payment-method status؛ تبقى تلك احتمالات حسابية لا نتائج مؤكدة.
- تشغيلات سابقة كانت تنفذ على SHA `f874334`، بينما فشلت تشغيلات لاحقة قبل الخطوات بما فيها تشغيلات وثائقية. التشغيل الحالي `39174961152` يكرر التوقيع نفسه على SHA الكود الجديد.
- واجهة GitHub Status الرسمية التي فُحصت في 2026-10-18 كانت آخر تحديثها `2026-10-18T20:09:27Z`، ولا تُظهر incident معلنة مطابقة بعد ذلك التوقيت في feed الذي تمت قراءته. feed يسجل حادثة Actions بتاريخ 12 أكتوبر وحادثة تأخر logs بتاريخ 13 أكتوبر؛ سجل GitHub يذكر أن تنفيذ workflows لم يتأثر بحادثة تأخر logs. غياب incident معلنة لا ينفي عطل provisioning غير معلن أو حدثاً لاحقاً لتحديث الصفحة.

## الحلول العملية

1. راجع Billing & budgets للحساب المالك للمستودع: Actions minutes المستهلكة والمتاحة، ميزانية Actions، وأي منع إنفاق/وسيلة دفع. لا تغيّر إعداداً مالياً آلياً هنا.
2. إذا كانت الحصة والميزانية سليمتين، افتح تذكرة GitHub Support وأرفق Run ID `39174961152` وJob IDs `117815619650` و`117815619806`، والـSHA والتوقيت UTC، مع توضيح `runner_id=0` و`steps=[]`. اطلب فحص runner provisioning telemetry. لا تغيّر YAML قبل تشخيص سبب تخصيص runner.
3. كمسار استمرارية، يمكن للمالك إنشاء runner ذاتي مؤقت على Linux x64 باستخدام مضيف يملكه، ثم تقييده إلى jobs موثوقة وبلا أسرار إنتاج. لا تُشغّل Pull Request غير موثوق على runner دائم؛ لم يُنشأ runner ذاتي ضمن هذا العمل.
4. إلى حين الإصلاح، تستمر اختبارات Node/SQLite المحلية وعقود API المعزولة، وتُسجل Flutter/Web/Android/CI غير المنفذة كـpending لا كـPASS. بناء Web/Android محلياً غير متاح في Sandbox الحالي لأن Flutter SDK الرسمي للمشروع لا يوفّر Linux ARM64، كما أن GitHub preview-runner لم يُخصص.

## مصادر خارجية رسمية

- اختيار runner وتسمية `ubuntu-latest`: https://docs.github.com/actions/using-jobs/choosing-the-runner-for-a-job
- فوترة Actions والحصص الخاصة بالمستودعات الخاصة: https://docs.github.com/billing/managing-billing-for-github-actions/about-billing-for-github-actions
- حدود Actions: https://docs.github.com/en/actions/reference/limits
- استكشاف workflows وrunner/billing/status: https://docs.github.com/actions/monitoring-and-troubleshooting-workflows/troubleshooting-workflows
- GitHub Status incidents API: https://www.githubstatus.com/api/v2/incidents.json
- GitHub Support: https://support.github.com/contact

## قرائن مجتمعية غير رسمية

نوقشت أعراض مشابهة (صفر خطوات، بلا runner أو logs) في https://github.com/orgs/community/discussions/209001 وhttps://github.com/orgs/community/discussions/209031. هذه نقاشات مجتمعية غير رسمية وليست دليلاً على سبب الفشل في هذا المستودع؛ تفيد فقط بأن المشكلة قد تقع قبل بدء VM، وأن التحقق من الحصة/الإعدادات ورفع ticket مع Run/Job IDs خطوات متابعة معقولة.


## تحديث 2026-10-19 — المرحلة الخامسة

Quality run `39175629898` على SHA `d11b05b28c40217dc11285b330fb251335a8f302` انتهى مرتين قبل الخطوات. في المحاولة الثانية `run_attempt=2` اكتمل jobَي `file-size` (`117817581819`) و`server` (`117817582103`) بالفشل، وكل منهما `runner_id=0`, `runner_name` فارغ و`steps=[]`; لا توجد logs أو نتائج اختبار. هذا استمرار لنمط provisioning، لا دليل على فشل تطبيق. اجتاز SHA نفسه محلياً lint/build و111 اختبار خادم و6 اختبارات release scripts. تستمر إعادة التحقق عن بعد كمتابعة عند عودة تخصيص runner؛ لم يُنشأ runner ذاتي ولم تُعدّل إعدادات production.


## تحديث 2026-10-19 — المرحلة الخامسة والسادسة

Quality على commit توثيق الخامسة `bf11f7f30c9fb140be87eaa5e3f1206466e2b865` (run `39175794693`) انتهى في jobَي `file-size` (`117818065418`) و`server` (`117818065716`) مع `runner_id=0`, `steps=[]`. على commit الشحن `08a0847da1818b9ce1ba56c38a051881ee749cf6` انتهت Quality `39176500043` وإعادتها الثانية قبل الخطوات (`server` `117820224337`, `file-size` `117820224500`)؛ وفشل Flutter Build `39176500210` في `build` (`117820227229`) على `runner_id=0`, بينما `production-release` بقي skipped. Quality على SHA الإصلاح النهائي `f293ac94fccc48afb229fb8b0cd72e7cd8677c33` (run `39176650025`) انتهت في `server` (`117820592244`) و`file-size` (`117820592069`) بلا تخصيص runner أو steps. لم تُنفذ اختبارات CI أو Flutter build في هذه التشغيلات. التحقق المحلي على SHA النهائي: lint/build، 113/113 server tests و6/6 release scripts ناجحة؛ Flutter/Dart غير متاحين محلياً على ARM64. يستمر التنفيذ حسب التفويض، وتبقى إعادة CI عند استعادة provisioning.


## تحديث 2026-10-19 — المرحلة السابعة

على commit واجهة المرحلة السابعة `56cf9d66c34840bde0e795a8a860d2703b04afa9` انتهى Quality run `39177440616` في المحاولة الثانية (`server` job `117822984358`, `file-size` job `117822984192`) مع `runner_id=0` و`steps=[]`. Flutter Build run `39177440628` انتهى في المحاولة الثانية كذلك؛ `build` job `117822988338` له `runner_id=0` و`steps=[]`، و`production-release` job `117822989407` بقي `skipped`.

بعد ملاحظة مراجعة مستقلة وصححناها باختبار تاريخ refresh العائلي، دُفع SHA النهائي `e53393330c84f424969aaf1598414cb3f2eda96b`. Quality run `39177816424` انتهى في المحاولة الثانية قبل التنفيذ: `server` job `117824085870` و`file-size` job `117824085988` كلاهما `runner_id=0`, `steps=[]`. لم تنفذ أي من هذه التشغيلات خطوات اختبار أو بناء. محلياً نجحت lint/build و114/114 server tests و6/6 release scripts؛ Flutter/Dart غير متاحين على Linux AArch64، فلا يُسجل Flutter PASS.
