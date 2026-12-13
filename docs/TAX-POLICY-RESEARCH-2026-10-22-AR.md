# تصميم محرك ضرائب قابل للتهيئة — نتائج البحث الرسمي

**التاريخ:** 2026-10-22
**القرار التصميمي:** لا تُربط الضريبة بالدولة داخل الشيفرة، ولا يُفترض معدل عالمي. لكل شركة/ولاية ملف قواعد مؤرخ يحمل نوع الضريبة، نطاقها، أساسها، طريقة عرض السعر، الحسابات، المستندات، الإقرار، مصدر القاعدة، وتاريخ السريان.

## ما ثبت من المصادر

اتفاقية ضريبة القيمة المضافة الخليجية إطار يجب نقله إلى تشريعات كل دولة، وليست قانونًا موحدًا يبرر تفعيل 5% في كل دولة. وهي تميز التوريدات والاستيراد والتوريد العكسي والفواتير والإقرارات والاحتفاظ بالسجلات، مع ترك تفاصيل تطبيقية للتشريع المحلي. [1] [2]

السعودية تطبق VAT أساسية بنسبة 15% منذ 2020-07-01، مع صفر وإعفاءات حسب نوع التوريد، وتطبق الفوترة الإلكترونية مرحليًا عبر ZATCA/FATOORA. ضريبة الاستقطاع وحدة مستقلة لدفعات محددة إلى غير المقيمين، ولا تُستنتج من VAT أو من جنسية المورد وحدها. [3] [4] [5]

الإمارات تطبق VAT بنسبة 5%، وضريبة شركات مستقلة عن VAT؛ قطر توضح رسميًا أن VAT لم تُطبق، والكويت ورد في المصدر الرسمي/التقرير المعتمد أن إدخال VAT لم يُنفذ. لذلك تكون حالة الضريبة في دولة ما `not_applicable` أو `out_of_scope` عندما لا يوجد قانون محلي نافذ، وليست `zero-rated` أو `exempt`. [6] [7] [8]

البحرين تطبق 10% منذ 2022-01-01، وعُمان تطبق 5% مع صفر وإعفاءات وقواعد استيراد واحتساب عكسي واستقطاع منفصل. اليمن يستخدم في المصادر الرسمية مفهوم الضريبة العامة على المبيعات وقواعد دخل واستقطاع وخصم وإضافة؛ ولا يجوز تثبيت معدل يمني عام دون مطابقة جدول رسمي نافذ ومحدد بالعملية. [9] [10] [11]

## سياسة المنتج المعتمدة

- أنواع مستقلة: VAT، GST/ضريبة مبيعات، withholding، income/corporate، excise، customs، وpayroll خارج VAT.
- حالات مستقلة: standard، zero-rated، exempt، out-of-scope، reverse-charge، import، withholding.
- إعدادات عامة يختار منها المستخدم: تفعيل المحرك، إظهار الضريبة بلا إظهار/ملخص/على السطر، السعر شامل أو غير شامل، التقريب على السطر أو المستند، وأنواع الضريبة ونطاق المستند: مبيعات، مشتريات، مدفوعات، دخل.
- كل قاعدة تحمل: `tax_type`, `treatment`, `scope`, `rate_bps` أو صيغة، `base`, `effective_from/to`, حسابات المخرجات والمدخلات والالتزام، مصدرًا رسميًا، وحالة اعتماد.
- `reverse charge` ليس `withholding`. الأول احتساب العميل للضريبة، والثاني استقطاع من دفعة لمستفيد وفق نوع دخل وإقامة وعقد واتفاقية.
- القيود المحاسبية تفصل Output VAT وInput VAT القابل وغير القابل وImport VAT وReverse-charge وWHT والانتقائية والجمارك. لا تصبح VAT إيرادًا/مصروفًا إلا بقدر عدم القابلية للخصم.
- لا تُعدّل معاملة تاريخية عند تغيير الإعداد. التغيير يبدأ من تاريخ سريان مستقبلي، والتصحيح يمر بمستند/قيد/إقرار معدل موثق.

## ما نُفذ في الكود

الهجرة `043_tax_policy_engine` تنشئ `tax_settings` و`tax_rules` و`tax_settings_audit` مع منع تعديل/حذف التدقيق. الإعدادات تُزرع معطلة، بلا دولة أو معدل، ولا تُقبل القواعد الخاضعة بلا نسبة أو بلا تاريخ سريان. توجد API للإعدادات والقواعد وتحقق من عزل حسابات الشركة، واختبارات انحدار.

## مراجع

[1]: https://zatca.gov.sa/en/RulesRegulations/Taxes/Pages/VATUnifiedAgreement.aspx "ZATCA — GCC VAT Unified Agreement"
[2]: https://tax.gov.ae/DataFolder/Files/Legislation/02-GCC-VAT-Agreement.pdf "UAE Federal Tax Authority — GCC VAT Agreement PDF"
[3]: https://zatca.gov.sa/en/RulesRegulations/VAT/Pages/default.aspx "ZATCA — VAT rules"
[4]: https://zatca.gov.sa/en/E-Invoicing/Introduction/Pages/What-is-e-invoicing.aspx "ZATCA — What is e-invoicing"
[5]: https://zatca.gov.sa/ar/HelpCenter/guidelines/Documents/General-Guideline-for-Withholding-Tax-In-accordance-with-the-provisions-of-the-Income-Tax-Law-and-its-Implementing-Regulations.pdf "ZATCA — Withholding Tax General Guideline"
[6]: https://tax.gov.ae/en/taxes/vat.aspx "UAE Federal Tax Authority — VAT"
[7]: https://gta.gov.qa/en/investors-guide "Qatar General Tax Authority — Investor Guide"
[8]: https://www.imf.org/-/media/files/publications/cr/2026/english/1kwtea2026001-source-pdf.pdf "IMF — Kuwait Article IV report"
[9]: https://www.bahrain.bh/wps/portal/en/BNP/HomeNationalPortal/ContentDetailsPage/!ut/p/z0/lY9BT8JAEIX_ynpoogezQ6uAR5GEaoKgJgh7IdN2LCPtbOluG36-LfFA5ORxJu99-Z42eq2NYMs5eraCRXdvzHA7eL6HePwEsJzehfC2engfTuYDmM8i_UGiX7Q5D8WvyykMF_F4FI4m0WIV9RT-PhzMozapFU9Hr9eJVFuSADCxjVd-R2rPkme2DCDBXY0sKoQIAqipQE-Z8rbi1AWQN5x1SVXVLClXBTllv04A6uC25FS17Dr9U_-v3OWC_8o1joWcUyiZYmnJ-ZLEX3q2WDSkMMv6Hx7VdYv-pmuc43rz37W62s8-b83m6gcBLJvw/ "Bahrain National Portal — VAT"
[10]: https://tms.taxoman.gov.om/portal/tax-rate "Oman Tax Authority — VAT rates"
[11]: https://tax.gov.ye/salestaxes/ "Yemen Tax Authority — Sales taxes"
