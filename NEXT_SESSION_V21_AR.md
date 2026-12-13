# نقطة استمرارية v21
اقرأ V21_EXECUTION_PLAN.md وBUILD_AND_RELEASE_PROMPT_AR.md أولاً.
التغييرات تعتمد المستودعات الموجودة، لا migrations إضافية ولا شاشة كتالوج موازية.
المسار المالي: LocalOrderWorkflow → LocalSalesAccounting → saleEntry/paymentEntry وStockBook. التخزين الذري عبر LocalDatabase.transaction المتداخل.
البنوك والمحافظ: PaymentDestinationStore وPaymentAccountDialog؛ ledgerAccountId إلزامي، مرتبط بحساب posting نشط لشركة واحدة، الأسماء من القاعدة.
المراجعة: LocalPaymentService يربط العقود الموجودة لوسائل الدفع والإثبات؛ الفتح الخارجي لا يعد إثبات دفع.
الكتالوج: CatalogHubScreen الأصلي، CatalogProductMedia مشترك؛ /catalog-editor يفتح نفس المركز بدلاً من محرر بلا حفظ.
تقسيم الملفات: Dart part وextensions، لا نسخ منطق ولا مخازن ثانية. local_sales_invoice مستند مشتق من الطلب ذاته وليس طلباً ثانياً.
قبل الإنتاج ابدأ بسجل BLOCKED-SYNC ثم FX، إتمام رد الأموال، مزود رفع الفيديو، الفاتورة الرسمية، وأجهزة الروابط الخارجية.
لا تعاود حل الشاشة السوداء لمجرد أنها ذُكرت قديماً؛ اثبتها بكونسول وشبكة ولقطة أولاً. احفظ v20 حتى ينجح فحص v21.
