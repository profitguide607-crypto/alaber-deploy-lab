class StoreCompany {
  const StoreCompany({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.currency,
  });

  final String id;
  final String nameAr;
  final String nameEn;
  final String currency;

  String nameFor(bool arabic) {
    final primary = (arabic ? nameAr : nameEn).trim();
    final fallback = (arabic ? nameEn : nameAr).trim();
    return primary.isNotEmpty
        ? primary
        : fallback.isNotEmpty
        ? fallback
        : arabic
        ? 'أكمل ملف الشركة'
        : 'Complete company profile';
  }

  factory StoreCompany.fromJson(Map<String, dynamic> json) => StoreCompany(
    id: json['id'].toString(),
    nameAr: (json['name_ar'] ?? json['name_en'] ?? json['code']).toString(),
    nameEn: (json['name_en'] ?? json['name_ar'] ?? json['code']).toString(),
    currency: (json['functional_currency'] ?? json['currency'] ?? '')
        .toString(),
  );
}

class CatalogCategory {
  const CatalogCategory({
    required this.id,
    required this.slug,
    required this.nameAr,
    required this.nameEn,
    this.isCached = false,
  });

  final String id;
  final String slug;
  final String nameAr;
  final String nameEn;
  final bool isCached;

  String nameFor(bool arabic) => arabic ? nameAr : nameEn;

  factory CatalogCategory.fromJson(
    Map<String, dynamic> json, {
    bool isCached = false,
  }) => CatalogCategory(
    id: json['id'].toString(),
    slug: json['slug'].toString(),
    nameAr: (json['name_ar'] ?? json['name_en'] ?? '').toString(),
    nameEn: (json['name_en'] ?? json['name_ar'] ?? '').toString(),
    isCached: isCached,
  );
}

class StoreWarehouse {
  const StoreWarehouse({
    required this.id,
    required this.nameAr,
    required this.nameEn,
  });

  final String id;
  final String nameAr;
  final String nameEn;

  String nameFor(bool arabic) => arabic ? nameAr : nameEn;

  factory StoreWarehouse.fromJson(Map<String, dynamic> json) => StoreWarehouse(
    id: json['id'].toString(),
    nameAr: (json['name_ar'] ?? json['name_en'] ?? json['code']).toString(),
    nameEn: (json['name_en'] ?? json['name_ar'] ?? json['code']).toString(),
  );
}

class CatalogBrand {
  const CatalogBrand({required this.slug, required this.name});

  final String slug;
  final String name;

  factory CatalogBrand.fromJson(Map<String, dynamic> json) => CatalogBrand(
    slug: json['slug'].toString(),
    name: json['name'].toString(),
  );
}

class StoreProduct {
  const StoreProduct({
    required this.id,
    required this.slug,
    required this.sku,
    this.imageUrl,
    this.imageAlt,
    this.brandName,
    required this.nameAr,
    required this.nameEn,
    required this.currency,
    this.category,
    this.priceMinor,
    this.inStock = false,
    this.isCached = false,
    this.availabilityKnown = true,
  });

  final String id;
  final String slug;
  final String sku;
  final String? imageUrl;
  final String? imageAlt;
  final String? brandName;
  final String nameAr;
  final String nameEn;
  final String currency;
  final String? category;
  final int? priceMinor;
  final bool inStock;
  final bool isCached;
  final bool availabilityKnown;

  String nameFor(bool arabic) => arabic ? nameAr : nameEn;

  factory StoreProduct.fromJson(
    Map<String, dynamic> json, {
    bool isCached = false,
  }) => StoreProduct(
    id: json['id'].toString(),
    slug: (json['slug'] ?? json['id']).toString(),
    sku: (json['sku'] ?? '').toString(),
    imageUrl: json['image_url']?.toString(),
    imageAlt: (json['image_alt'] ?? json['image_alt_text'] ?? json['alt_text'])
        ?.toString(),
    brandName: json['brand_name']?.toString(),
    nameAr: (json['name_ar'] ?? json['name_en'] ?? '').toString(),
    nameEn: (json['name_en'] ?? json['name_ar'] ?? '').toString(),
    currency: (json['currency'] ?? '').toString(),
    category: json['category_name']?.toString(),
    priceMinor: isCached ? null : (json['price_minor'] as num?)?.toInt(),
    inStock: !isCached && (json['in_stock'] == true || json['in_stock'] == 1),
    isCached: isCached,
    availabilityKnown:
        !isCached &&
        json['availability_known'] != false &&
        json['availability_known'] != 0,
  );
}

class CurrencyUnit {
  const CurrencyUnit(this.code, this.minorUnit);

  final String code;
  final int minorUnit;

  factory CurrencyUnit.fromJson(Map<String, dynamic> json) => CurrencyUnit(
    json['code'].toString(),
    (json['minor_unit'] as num?)?.toInt() ?? 2,
  );

  String format(int minor) {
    final digits = minorUnit.clamp(0, 4);
    var scale = 1;
    for (var index = 0; index < digits; index++) {
      scale *= 10;
    }
    final absolute = minor.abs();
    final whole = (absolute ~/ scale).toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    final fraction = digits == 0
        ? ''
        : '.${(absolute % scale).toString().padLeft(digits, '0')}';
    return '${minor < 0 ? '-' : ''}$whole$fraction $code';
  }
}

class CatalogQuery {
  const CatalogQuery({
    this.companyId,
    this.warehouseId,
    this.text,
    this.category,
    this.brand,
    this.minPriceMinor,
    this.maxPriceMinor,
    this.sort = 'newest',
    this.inStockOnly = false,
    this.offset = 0,
  });

  final String? companyId;
  final String? warehouseId;
  final String? text;
  final String? category;
  final String? brand;
  final int? minPriceMinor;
  final int? maxPriceMinor;
  final String sort;
  final bool inStockOnly;
  final int offset;

  @override
  bool operator ==(Object other) =>
      other is CatalogQuery &&
      other.companyId == companyId &&
      other.warehouseId == warehouseId &&
      other.text == text &&
      other.category == category &&
      other.brand == brand &&
      other.minPriceMinor == minPriceMinor &&
      other.maxPriceMinor == maxPriceMinor &&
      other.sort == sort &&
      other.inStockOnly == inStockOnly &&
      other.offset == offset;

  @override
  int get hashCode => Object.hash(
    companyId,
    warehouseId,
    text,
    category,
    brand,
    minPriceMinor,
    maxPriceMinor,
    sort,
    inStockOnly,
    offset,
  );
}
