part of 'app_strings.dart';

extension AppStringsMarketplace on AppStrings {
  String get store => _t('المتجر', 'Store');
  String get searchHint =>
      _t('ابحث بالاسم أو رمز SKU', 'Search by product name or SKU');
  String get filters => _t('الفلاتر', 'Filters');
  String get clearSearch => _t('مسح البحث', 'Clear search');
  String get brandFilter => _t('العلامة التجارية', 'Brand');
  String get allBrands => _t('كل العلامات', 'All brands');
  String get minimumPrice => _t('أقل سعر', 'Minimum price');
  String get maximumPrice => _t('أعلى سعر', 'Maximum price');
  String get sortBy => _t('الترتيب حسب', 'Sort by');
  String get sortNewest => _t('الأحدث', 'Newest');
  String get sortPriceLowToHigh =>
      _t('السعر: من الأقل للأعلى', 'Price: low to high');
  String get sortPriceHighToLow =>
      _t('السعر: من الأعلى للأقل', 'Price: high to low');
  String get sortName => _t('الاسم', 'Name');
  String get inStockOnly => _t(
    'المتاح في المستودع المحدد فقط',
    'Available in selected warehouse only',
  );
  String get applyFilters => _t('عرض النتائج', 'Show results');
  String get clearFilters => _t('مسح الفلاتر', 'Clear filters');
  String get invalidPriceRange => _t(
    'تحقق من نطاق السعر؛ الحد الأدنى يجب ألا يتجاوز الأعلى.',
    'Check the price range; the minimum must not exceed the maximum.',
  );
  String get stockUnknown => _t(
    'حالة المخزون غير معروفة دون اتصال',
    'Stock status unknown while offline',
  );
  String get inStock => _t('متوفر', 'In stock');
  String get outOfStock => _t('غير متوفر', 'Out of stock');
  String get cachedDescriptionOnly => _t(
    'بيانات وصفية مخزنة مؤقتاً؛ السعر والتوفر يحتاجان اتصالاً بالسيرفر.',
    'Cached description only; current price and availability require the server.',
  );
  String get cart => _t('السلة', 'Cart');
  String get addToCart => _t('أضف إلى السلة', 'Add to cart');
  String get checkoutOnlineOnly => _t(
    'يلزم الاتصال بالسيرفر لإتمام الطلب وتأكيد السعر والمخزون.',
    'Connect to the server to place an order and verify price and stock.',
  );
  String get quoteCurrencyOptional =>
      _t('عملة الاقتباس (اختياري)', 'Quote currency (optional)');
  String get companyCurrencyDefault =>
      _t('عملة الشركة الوظيفية', 'Company functional currency');
  String get quoteCurrencyHelp => _t(
    'يحسب السيرفر الاقتباس عند إرسال الطلب. الطلب والفاتورة والقيد يبقون بعملة الشركة الوظيفية؛ الاقتباس لا يثبت الدفع.',
    'The server calculates the quote when placing the order. Order, invoice, and journal stay in the company functional currency; the quote is not proof of payment.',
  );
  String get orderQuote =>
      _t('اقتباس استرشادي محفوظ للطلب', 'Indicative quote saved with order');
  String get quoteRate => _t('سعر التحويل النسبي', 'Conversion rate ratio');
  String get quoteRateAt => _t('وقت سريان السعر', 'Rate effective at');
  String get checkoutRejected => _t(
    'تعذر إنشاء الطلب: تحقق من العنوان والتوفر وصحة عملة الاقتباس.',
    'Could not place the order; check address, availability, and quote currency.',
  );
  String get cartRefreshedAfterConflict => _t(
    'تغير السعر أو التوفر؛ تم تحديث السلة، راجعها قبل إعادة الطلب.',
    'Price or availability changed; the cart was refreshed. Review it before retrying.',
  );
  String get cartRefreshFailedAfterConflict => _t(
    'تغير السعر أو التوفر وتعذر تحديث السلة. تحقق من الاتصال ثم أعد تحميلها.',
    'Price or availability changed and the cart could not be refreshed. Check your connection and reload it.',
  );
  String get couponCode => _t('رمز القسيمة', 'Coupon code');
  String get couponCodeOptional =>
      _t('رمز القسيمة (اختياري)', 'Coupon code (optional)');
  String get couponCheckoutHelp => _t(
    'يُتحقق من القسيمة ويُحسب الخصم عند تأكيد الطلب.',
    'The coupon is validated and the discount calculated when placing the order.',
  );
  String get selectCompany => _t('اختر المتجر', 'Choose a store');
  String get companySelectionNote => _t(
    'اختيار المتجر لا يغيّر حساب الدخول ولا يمنح صلاحية إدارية.',
    'Choosing a store does not change your login identity or grant administrative access.',
  );
  String get orderStatus => _t('الحالة', 'Status');
  String get orderTotal => _t('الإجمالي', 'Total');
  String get cartSubtotal =>
      _t('المجموع الفرعي قبل الخصم', 'Subtotal before discounts');
  String get cartPriceEstimateHelp => _t(
    'الإجمالي استرشادي؛ يعيد السيرفر التحقق من الأسعار والمخزون عند تأكيد الطلب.',
    'Estimate only; the server revalidates prices and inventory when placing the order.',
  );
}
