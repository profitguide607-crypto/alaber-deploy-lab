# المرحلة 02 — إغلاق CRUD عناوين العملاء

## التنفيذ

أضيفت مسارات `PATCH /addresses/:addressId` و`DELETE /addresses/:addressId` مع تحقق ملكية المستخدم. أضيفت عمليات `updateAddress` و`deleteAddress` إلى CommerceRepository، وربطت شاشة الحساب بقائمة إجراءات مستقلة للتعديل والحذف، مع تأكيد قبل الحذف.

في حالة انقطاع الشبكة، تُحدّث الحالة المحلية ويُسجل Outbox بالعملية الحقيقية (`update` أو `delete`). تم تعديل `CommerceSyncApplier` ليستخدم `entityId` عند tombstone الحذف وليطبق التعديل بدلاً من إعادة السجل القديم.

## التحقق

- TypeScript lint: ناجح.
- اختبارات الخادم: 116/116 ناجحة.
- line limits: ناجح، ولا يوجد ملف فوق 500 سطر.
- Flutter CI: ينتظر نتيجة GitHub لأن SDK المحلي غير قابل للتنفيذ على aarch64.

## القرار

CRUD العناوين مغلق وظيفياً في Online وOffline المؤجل، مع بقاء اختبار جهاز Flutter الفعلي مطلوباً ضمن بوابة الإصدار.
