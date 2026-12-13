# عوائق الجولة 40-D

- {task_id: PCM-BUILD-01, blocker_type: DEFAULT_BRANCH_WORKFLOW, attempted: "gh workflow run", failed_reason: "404؛ ملف workflow غير موجود على الفرع الافتراضي", next_action: "المشغّل push نجح لنفس الفرع في run 45078088223؛ لا عائق للبناء المتحقق منه ولا حاجة إلى دفع main"}
- {task_id: PCM-SEC-01, blocker_type: BLOCKED_BY_OWNER_ENV, attempted: "تدقيق bootstrap وNest وOTP والاحتفاظ واختبار محلي", failed_reason: "لم يُتحقق من إعدادات تسجيل Nest وOTP والاحتفاظ على مضيف القبول", next_action: "تحقق من الإعدادات الفعلية بسجلات منقّحة وبيانات اصطناعية وسياسة احتفاظ معتمدة"}
- {task_id: ARCHIVE, blocker_type: LOCAL_EVIDENCE_REFERENCES, attempted: "رفع 001–038 و4 نسخ مشفرة والتحقق من SHA", failed_reason: "الحذف الجماعي للدورات يكسر إشارات الأدلة المحلية في السجل", next_action: "أبقِ المراجع المحلية؛ لا تنقلها نهائياً إلا بخطة تحفظ تحقق البوابة دون إضعافها"}
- {task_id: PCM-QA-01, blocker_type: BLOCKED_BY_HUMAN_REVIEWER, attempted: "تجهيز مرشح ويب متحقق من بصمته", failed_reason: "مصفوفة 26 صفاً لم تُشغّل في هذه الجولة", next_action: "نفّذ النقر واللقطات وARIA على الأثر المثبت، ثم قدّم المعاينة للمراجعة"}
- {task_id: MERGE, blocker_type: PRODUCTION_GATE, attempted: "بوابة الإنتاج run-04", failed_reason: "exit 1 وsoftware_open=40", next_action: "لا دمج ولا دفع main قبل اجتياز بوابة الإنتاج"}
