# وحدة السوق متعددة المصادر والعروض والعمولات

**الحالة:** تصميم معتمد للتنفيذ التدريجي
**الإصدار:** 1.0
**المجال:** AlABER — المرحلة الثانية

## القرار المعماري

هذه الوحدة ليست فلتراً إضافياً على كتالوج AlABER. هي طبقة مستقلة تربط كتالوج الشركة بمصادر خارجية وأنماط توريد مختلفة، مع إبقاء البيع Online وOffline ومحاسبة الشركة تحت مصدر الحقيقة المركزي.

يدعم النموذج المقترح موردين مباشرين، علامات تجارية، أسواقاً عامة، B2B wholesale، دروبشيبنغ/تعاون تجار التجزئة، وسطاء، وكلاء، أصنافاً بالتصريف/الأمانة، ومنتجات جاهزة للشحن أو تحتاج RFQ/تفاوض. لا تُعامل هذه الأنواع كأسماء منصات ثابتة؛ بل كـ `source_type` و`partner_role` و`fulfillment_mode` قابلة للتوسعة.

تُظهر المقارنة العالمية نمطاً مشتركاً: Amazon يميز FBA/FBM ورسوم الإحالة والأهلية والعروض؛ Alibaba يفصل Ready to Ship عن RFQ والتفاوض وMOQ؛ Shopify Collective يفصل المورد عن تاجر التجزئة وقوائم الأسعار والمزامنة؛ Faire يبني سوق الجملة على قبول العلامة وحدود الطلب والعروض؛ Etsy يفرض تحقق البائع وسياسات القائمة والعروض؛ وMercado Libre يربط سمعة البائع وحالات الإدراج والمخزون متعدد المستودعات والعروض. هذه الأنماط موثقة في المصادر أدناه، لكنها ليست سياسات AlABER.

## قاعدة الحقيقة وعدم الاختراع

كل حقيقة واردة من مصدر خارجي يجب أن تحمل المصدر، المنطقة، نسخة السياسة، وقت السريان، ورابط الدليل. القيم غير المعروفة تحفظ كـ `unknown` أو `not_documented` ولا تتحول إلى صفر أو «لا يوجد». شارة Verified لا تعني ضمان الأصالة، وMOQ لخصم كمية لا يعني حداً أدنى عاماً للطلب، وانتهاء listing لا يعني انتهاء المنتج.

أما ما تقرره AlABER داخلياً فيسجل كـ `design_policy` مستقل قابل للتعديل. لا تعرض الواجهة قراراً داخلياً على أنه قاعدة Amazon أو Alibaba أو غيرها.

## نموذج الأطراف والمصادر

- **Source:** قناة أو مزود خارجي؛ مثل B2B أو marketplace أو مورد مباشر.
- **Partner:** الطرف التجاري المرتبط بالشركة؛ Supplier، Brand، Broker، Agent، Consignment Owner، أو Marketplace Operator.
- **Listing:** عرض مصدر خارجي مربوط بمنتج/متغير داخلي أو بمنتج خارجي قبل الربط.
- **Fulfillment:** supplier-fulfilled، retailer-fulfilled، platform-fulfilled، أو third-party logistics.
- **Approval case:** حالة اعتماد مستقلة للبائع أو القائمة أو الفئة أو التنفيذ أو أهلية المشتري.

الشريك قد يحمل أكثر من دور، لكن كل صلاحية ونطاق موافقة يظل مرتبطاً بالشركة والمصدر والبلد والقائمة.

## دورة المستندات

`مصدر → شريك → دليل واعتماد → قائمة مسودة → ربط منتج/متغير → سياسة MOQ وشرائح السعر → عرض → نشر → طلب بيع أو RFQ → تنفيذ وتتبع → مرتجع/نزاع → تسوية وعمولة`.

وللمشتريات المباشرة:

`طلب شراء → موافقة → أمر شراء → فحص MOQ/السعر/العملة → اعتماد المورد → استلام جزئي/كامل → lot/expiry عند الحاجة → قيد مخزون ومورد → تسوية`.

لا يتحول RFQ أو التفاوض إلى طلب ملزم قبل قبول الطرفين. لا يُسمح بالنشر إذا كانت الموافقة المطلوبة مفقودة أو المنتج مقيداً أو قاعدة السعر/العملة منتهية.

## قواعد MOQ والأسعار

MOQ سياسة لا قيمة واحدة. يمكن أن تكون على المورد أو القائمة أو المتغير أو أول طلب أو إعادة الطلب أو سلة مختلطة. يجب تخزين الوحدات والقيمة والعملة وفترة السريان وقابلية التفاوض والدليل.

شرائح السعر والخصم الكمي منفصلة عن MOQ. يرفض الخادم الطلب إذا كان الحد الأدنى موثقاً ومطبقاً، ويعرض سبب الرفض وحد السياسة. إذا كانت القيمة `unknown` فلا يفرض النظام رقماً مخمناً.

## الصلاحية والدفعات والتصريف

تتبع الصلاحية ليس قدرة عامة لكل مصدر. لذلك يعلن كل مصدر capability من الحالات `unsupported` أو `optional_lot_level` أو `required_for_category`.

عند تفعيل lot tracking تسجل الدفعة ورقمها وتاريخ التصنيع والانتهاء والكمية والمالك، ويُسمح بتطبيق FIFO أو FEFO حسب سياسة الشركة. قرب انتهاء الصلاحية يولد تنبيهاً ولا يمنع البيع تلقائياً إلا إذا قررت سياسة الفئة ذلك.

التصريف/التصفية نوع تنفيذ مستقل، وليس نتيجة حذف قائمة. يجب تسجيل سبب التصفية، موافقة الصلاحية، السعر، الكمية، الأثر المحاسبي، والجهة المستفيدة.

## العروض والخصومات

يدعم المحرك نسبة، مبلغاً ثابتاً، BOGO، حزمة، شريحة كمية، قسيمة، عرضاً زمنياً، شحناً مجانياً، مطابقة سعراً، وMake an Offer. لكل عرض نطاق، فترة، عملة، أهلية، سقف وحدات، سقف استخدام، مصدر تمويل، وقاعدة قابلية الجمع.

يفصل النظام بين خصم العميل، تكلفة المورد، عمولة الوكيل، ورسم المنصة. لا يخفض كود العميل مستحق المورد تلقائياً إلا إذا صرحت قاعدة التمويل بذلك.

## العمولات والصلاحيات

تدعم قاعدة العمولة اشتراكاً أو إدراجاً أو بيعاً/إحالة أو دفعاً أو تنفيذ/تخزين أو مرتجعاً أو تصريفاً أو إعلاناً. لكل قاعدة أساس الحساب: إجمالي، صافي، سطر، طلب، أو مبلغ ثابت، مع نسبة/حد أدنى/عملة/منطقة/فئة وفترة سريان.

الأدوار المقترحة:

- Buyer: اكتشاف، طلب، RFQ.
- Retailer: استيراد قوائم وقنواته.
- Supplier/Brand: قائمة وMOQ وسعر وتنفيذ.
- Agent/Sales representative: عرض أو إحالة ضمن النطاق الممنوح.
- Warehouse: مخزون وlot وFEFO.
- Finance: رسوم وتسويات وقيود.
- Compliance: الأدلة والموافقات.
- Support: مرتجعات ونزاعات.
- Admin: الموصلات والسياسات.

تفصل الصلاحيات بين read، propose، approve، publish، refund، settle، export. الموافقات المالية وتغيير العمولة والسياسة تحتاج مراجعة منفصلة وتدقيقاً.

## الشاشات المستقلة

1. **مركز السوق والمصادر:** بطاقات المصادر، حالة الاتصال، المنطقة، العملة، القدرات، آخر مزامنة، ومؤشرات النضج.
2. **دليل الشركاء:** الموردون والوكلاء والوسطاء وأصحاب التصريف، مع نوع الدور، الحالة، التحقق، الشركة والنطاق.
3. **مستكشف العروض:** فلاتر حقيقية capability-aware: المصدر، النوع، الشريك، البلد، الفئة، السعر، العملة، MOQ، المخزون، الحالة، التنفيذ، المهلة، الشهادات، العرض، الاستدامة، والصلاحية عند توفرها فقط.
4. **تفاصيل القائمة:** الحقائق الموثقة، الرابط، المنطقة، نسخة السياسة، السعر والشرائح، MOQ، lead time، التنفيذ، الأدلة، والمخاطر.
5. **الاعتمادات:** طابور طلبات الاعتماد مع الدليل والحالة والسبب والمراجع.
6. **العروض والخصومات:** إنشاء ومراجعة وتفعيل وجدولة العروض مع مصدر التمويل وقابلية الجمع.
7. **العمولات:** قواعد الوكلاء والمندوبين والتسويات، مع محاكاة صافي الطلب قبل النشر.
8. **المشتريات:** طلب شراء، موافقة، فحص MOQ، أمر شراء، استلام، اختلاف كمية، lot/expiry، ثم القيد.
9. **التسوية والنزاعات:** مبلغ إجمالي، خصم، شحن، رسم مصدر، عمولة وكيل، مرتجع، صافي مستحق، وسبب كل سطر.

كل شاشة لها حالات loading/empty/error/retry، وتعمل RTL/LTR وتستخدم تخطيط الهاتف/التابلت/Web دون نقل منطق الأعمال إلى Flutter.

## مؤشرات النضج المستهدفة

لا يُقاس النضج بعدد الأزرار. المستوى المستهدف للوحدة هو:

- **M1:** كتالوج مصادر يدوي وحقول أساسية.
- **M2:** قوائم، فلاتر، MOQ، موافقات، عروض، وصلاحيات مع تدقيق.
- **M3:** مزامنة مخزون وأسعار، RFQ، تنفيذ متعدد القنوات، عمولات وتسويات قابلة للتفسير.
- **M4:** lot/expiry وFEFO عند دعم المصدر، نزاعات، تسويات آلية، مراقبة SLA، وإعادة محاولة آمنة.
- **M5:** موصلات خارجية حقيقية، مراقبة صحة المزامنة، risk/quality scoring، staging، واختبارات استرداد ونشر.

الهدف في هذه المرحلة هو M3 كأساس إنتاجي متماسك، مع عدم ادعاء M4/M5 قبل وجود مزودات وبيانات واختبارات حقيقية. أُغلق الآن محرك العروض الأساسي وتكامل Checkout وسجل redemption، ومحرك العمولات بقواعد نافذة ومحاكاة واستحقاق محاسبي وعكس عند إلغاء الطلب، إضافة إلى BOGO والحزم وprice match وmake an offer. أُغلقت دورة المشتريات الأساسية من المسودة إلى الموافقة والطلب والاستلام المحاسبي وربط Lot/Expiry، مع سجل فروقات السعر والكمية المرتبط بكل استلام. تبقى الموصلات الخارجية وstaging والتسوية المتقدمة خارج هذا الإغلاق.

## مراجع المقارنة

[1]: https://sell.amazon.com/pricing "Amazon selling plans and referral fees"
[2]: https://sell.amazon.com/registration-guide "Amazon seller registration and verification"
[3]: https://sell.amazon.com/fulfillment-by-amazon "Amazon FBA fulfillment model"
[4]: https://sell.amazon.com/learn/inventory-management "Amazon inventory management"
[5]: https://seller.alibaba.com/businessblogs/how-to-safely-buy-and-sell-on-alibabacom-px001uhts "Alibaba.com safe buying and selling"
[6]: https://seller.alibaba.com/features "Alibaba.com seller features"
[7]: https://trade-tools.alibaba.com/help/moq/what-is-low-moq-when-buying-wholesale-and-can-it-be-negotiated "Alibaba MOQ guidance"
[8]: https://help.shopify.com/en/manual/online-sales-channels/shopify-collective "Shopify Collective overview"
[9]: https://help.shopify.com/en/manual/online-sales-channels/shopify-collective/suppliers/price-lists "Shopify Collective price lists"
[10]: https://help.shopify.com/en/manual/online-sales-channels/shopify-collective/retailers/discovery "Shopify Collective discovery"
[11]: https://www.faire.com/support/articles/360015479092 "Faire brand approval"
[12]: https://www.faire.com/support/articles/31165466729115 "Faire order minimums"
[13]: https://www.faire.com/support/articles/360015893392 "Faire fees"
[14]: https://www.faire.com/support/articles/46023609687323 "Faire lot and expiration handling"
[15]: https://www.etsy.com/legal/creativity/ "Etsy creativity standards"
[16]: https://www.etsy.com/legal/fees/ "Etsy fees"
[17]: https://help.etsy.com/hc/en-us/articles/115014260108-How-to-Set-Up-Sales-and-Discounts-for-Your-Shop "Etsy discounts"
[18]: https://help.etsy.com/hc/en-us/articles/115015691707-How-to-Use-SKU-for-Your-Inventory "Etsy inventory SKU"
[19]: https://global-selling.mercadolibre.com/landing/pricing "Mercado Libre Global Selling pricing"
[20]: https://sellers.mercadolibre.com/learning-center/news/get-to-know-your-promotion-central-and-offer-discounts "Mercado Libre promotions"
[21]: https://developers.mercadolibre.com.ar/es_ar/stock-multiwarehouse "Mercado Libre multi-warehouse stock"
[22]: https://www.mercadolibre.com.mx/ayuda/Compra-protegida_601 "Mercado Libre buyer protection"
