/// نماذج محرك الكتالوج. لا واجهة ولا شبكة هنا: منطق خالص قابل للاختبار،
/// ويُستعمل من شاشة الكتالوج الموحّدة ومن المتجر ومن الترحيل المحاسبي.
library;

class CatalogMoney2 {
  const CatalogMoney2(this.amount, this.currency);
  final int amount;
  final String currency;

  static const Map<String, int> decimals = <String, int>{
    'YER': 0,
    'SAR': 2,
    'AED': 2,
    'USD': 2,
    'EUR': 2,
    'JOD': 3,
  };

  int get scale => decimals[currency] ?? 2;
  bool get isPositive => amount > 0;

  CatalogMoney2 operator +(CatalogMoney2 other) {
    _same(other);
    return CatalogMoney2(amount + other.amount, currency);
  }

  CatalogMoney2 operator -(CatalogMoney2 other) {
    _same(other);
    return CatalogMoney2(amount - other.amount, currency);
  }

  CatalogMoney2 times(int qty) => CatalogMoney2(amount * qty, currency);

  void _same(CatalogMoney2 other) {
    if (other.currency != currency) {
      throw ArgumentError('لا يمكن جمع $currency مع ${other.currency}');
    }
  }

  String format({bool arabic = true}) {
    final String raw = amount.abs().toString().padLeft(scale + 1, '0');
    final String whole = scale == 0
        ? raw
        : raw.substring(0, raw.length - scale);
    final String frac = scale == 0
        ? ''
        : '.${raw.substring(raw.length - scale)}';
    final String grouped = whole.replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+$)'),
      (Match m) => '${m[1]},',
    );
    final String symbol = arabic
        ? (currency == 'YER' ? 'ر.ي' : currency)
        : currency;
    return '${amount < 0 ? '-' : ''}$grouped$frac $symbol';
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'amount': amount,
    'currency': currency,
  };

  static CatalogMoney2 fromJson(Map<String, dynamic> json) => CatalogMoney2(
    (json['amount'] as num?)?.toInt() ?? 0,
    json['currency']?.toString() ?? 'YER',
  );

  @override
  String toString() => 'CatalogMoney2($amount $currency)';
}

/// مسودة منتج داخل المحرك: سعر تكلفة + سعر بيع + خصم + عملة + مخزون مستودع.
class CatalogEngineDraft {
  CatalogEngineDraft({
    this.id,
    this.sku = '',
    this.nameAr = '',
    this.nameEn = '',
    this.description = '',
    this.videoUrl = '',
    this.companyId,
    this.warehouseId,
    this.categoryId,
    this.brandName = '',
    this.currency = 'YER',
    this.costPrice = 0,
    this.salePrice = 0,
    this.discountBp = 0,
    this.stockQty = 0,
    this.lowStockThreshold = 5,
    this.images = const <CatalogEngineImage>[],
    this.published = true,
    this.attributes = const <String, String>{},
  });

  final String? id;
  final String sku;
  final String nameAr;
  final String nameEn;
  final String description;
  final String videoUrl;
  final String? companyId;
  final String? warehouseId;
  final String? categoryId;
  final String brandName;
  final String currency;
  final int costPrice;
  final int salePrice;

  /// نقاط أساس: 1500 = 15%.
  final int discountBp;
  final int stockQty;
  final int lowStockThreshold;
  final List<CatalogEngineImage> images;
  final bool published;
  final Map<String, String> attributes;

  CatalogMoney2 get cost => CatalogMoney2(costPrice, currency);
  CatalogMoney2 get list => CatalogMoney2(salePrice, currency);

  CatalogEngineDraft copyWith({
    String? id,
    String? sku,
    String? nameAr,
    String? nameEn,
    String? description,
    String? videoUrl,
    String? companyId,
    String? warehouseId,
    String? categoryId,
    String? brandName,
    String? currency,
    int? costPrice,
    int? salePrice,
    int? discountBp,
    int? stockQty,
    int? lowStockThreshold,
    List<CatalogEngineImage>? images,
    bool? published,
    Map<String, String>? attributes,
  }) => CatalogEngineDraft(
    id: id ?? this.id,
    sku: sku ?? this.sku,
    nameAr: nameAr ?? this.nameAr,
    nameEn: nameEn ?? this.nameEn,
    description: description ?? this.description,
    videoUrl: videoUrl ?? this.videoUrl,
    companyId: companyId ?? this.companyId,
    warehouseId: warehouseId ?? this.warehouseId,
    categoryId: categoryId ?? this.categoryId,
    brandName: brandName ?? this.brandName,
    currency: currency ?? this.currency,
    costPrice: costPrice ?? this.costPrice,
    salePrice: salePrice ?? this.salePrice,
    discountBp: discountBp ?? this.discountBp,
    stockQty: stockQty ?? this.stockQty,
    lowStockThreshold: lowStockThreshold ?? this.lowStockThreshold,
    images: images ?? this.images,
    published: published ?? this.published,
    attributes: attributes ?? this.attributes,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'video_url': videoUrl,
    'sku': sku,
    'name_ar': nameAr,
    'name_en': nameEn,
    'description_ar': description,
    '_company': companyId,
    'warehouse_id': warehouseId,
    'category_id': categoryId,
    'brand_name': brandName,
    'currency': currency,
    'cost_price': costPrice,
    'price_minor': salePrice,
    'discount_bp': discountBp,
    'stock': stockQty,
    'low_stock_threshold': lowStockThreshold,
    'album': images.map((CatalogEngineImage i) => i.toJson()).toList(),
    'image_url': images.isEmpty ? null : images.first.reference,
    'state': published ? 'published' : 'draft',
    'attributes': attributes,
  };

  static CatalogEngineDraft fromJson(Map<String, dynamic> json) {
    final List<dynamic> album = (json['album'] as List?)?.isNotEmpty == true
        ? json['album'] as List
        : (json['image_url'] is String && '${json['image_url']}'.isNotEmpty
              ? [
                  {'id': 'cover', 'ref': json['image_url'], 'is_primary': true},
                ]
              : const <dynamic>[]);
    return CatalogEngineDraft(
      id: json['id']?.toString(),
      sku: json['sku']?.toString() ?? '',
      nameAr: json['name_ar']?.toString() ?? '',
      nameEn: json['name_en']?.toString() ?? '',
      description:
          (json['description_ar'] ?? json['description'])?.toString() ?? '',
      videoUrl: json['video_url']?.toString() ?? '',
      attributes: (json['attributes'] as Map? ?? {}).map(
        (k, v) => MapEntry('$k', '$v'),
      ),
      companyId: (json['_company'] ?? json['company_id'])?.toString(),
      warehouseId: json['warehouse_id']?.toString(),
      categoryId: json['category_id']?.toString(),
      brandName: json['brand_name']?.toString() ?? '',
      currency: json['currency']?.toString() ?? 'YER',
      costPrice: (json['cost_price'] as num?)?.toInt() ?? 0,
      salePrice: (json['price_minor'] as num?)?.toInt() ?? 0,
      discountBp: (json['discount_bp'] as num?)?.toInt() ?? 0,
      stockQty: (json['stock'] as num?)?.toInt() ?? 0,
      lowStockThreshold: (json['low_stock_threshold'] as num?)?.toInt() ?? 5,
      images: album
          .whereType<Map>()
          .map(
            (Map m) =>
                CatalogEngineImage.fromJson(Map<String, dynamic>.from(m)),
          )
          .toList(growable: false),
      published: (json['state']?.toString() ?? 'published') == 'published',
    );
  }
}

class CatalogEngineImage {
  const CatalogEngineImage({
    required this.id,
    required this.reference,
    this.altText = '',
    this.position = 0,
    this.isPrimary = false,
  });

  final String id;
  final String reference;
  final String altText;
  final int position;
  final bool isPrimary;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'ref': reference,
    'alt_text': altText,
    'position': position,
    'is_primary': isPrimary,
  };

  static CatalogEngineImage fromJson(Map<String, dynamic> json) =>
      CatalogEngineImage(
        id: json['id']?.toString() ?? '',
        reference: (json['ref'] ?? json['storageKey'] ?? '').toString(),
        altText: json['alt_text']?.toString() ?? '',
        position: (json['position'] as num?)?.toInt() ?? 0,
        isPrimary: json['is_primary'] == true || json['isPrimary'] == true,
      );
}

/// نتيجة تحقق واحدة برمز ثابت يسهل اختبارها وترجمتها.
class CatalogIssue {
  const CatalogIssue(this.code, this.message, {this.blocking = true});
  final String code;
  final String message;
  final bool blocking;

  @override
  String toString() => '$code: $message';
}

/// Company ownership is mandatory. An unpublished zero-stock definition may
/// wait for warehouse linking; stock and publication still require a warehouse.
List<CatalogIssue> validateEngineDraft(CatalogEngineDraft draft) {
  final List<CatalogIssue> out = <CatalogIssue>[];
  if (draft.companyId == null || draft.companyId!.trim().isEmpty) {
    out.add(
      const CatalogIssue('COMPANY_REQUIRED', 'اختر الشركة قبل إضافة أي منتج'),
    );
  }
  if ((draft.published || draft.stockQty != 0) &&
      (draft.warehouseId == null || draft.warehouseId!.trim().isEmpty)) {
    out.add(
      const CatalogIssue(
        'WAREHOUSE_REQUIRED',
        'اختر المستودع لتُربط الكمية بالسلة',
      ),
    );
  }
  if (draft.nameAr.trim().isEmpty) {
    out.add(const CatalogIssue('NAME_REQUIRED', 'اسم المنتج مطلوب'));
  }
  if (draft.sku.trim().isEmpty) {
    out.add(const CatalogIssue('SKU_REQUIRED', 'رمز الصنف (SKU) مطلوب'));
  }
  if (draft.stockQty < 0) {
    out.add(const CatalogIssue('STOCK_NEGATIVE', 'الكمية لا تكون سالبة.'));
  }
  if (draft.salePrice < 0 || (draft.published && draft.salePrice == 0)) {
    out.add(
      const CatalogIssue(
        'SALE_PRICE_INVALID',
        'سعر البيع يجب أن يكون أكبر من صفر',
      ),
    );
  }
  if (draft.costPrice < 0) {
    out.add(
      const CatalogIssue('COST_PRICE_INVALID', 'سعر التكلفة لا يكون سالباً'),
    );
  }
  if (draft.costPrice > draft.salePrice && draft.salePrice > 0) {
    out.add(
      const CatalogIssue(
        'COST_ABOVE_SALE',
        'سعر التكلفة أعلى من سعر البيع — البيع بخسارة',
        blocking: false,
      ),
    );
  }
  if (draft.discountBp < 0 || draft.discountBp > 9000) {
    out.add(
      const CatalogIssue('DISCOUNT_INVALID', 'الخصم يجب أن يكون بين 0% و90%'),
    );
  }
  if (draft.videoUrl.isNotEmpty) {
    final uri = Uri.tryParse(draft.videoUrl);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      out.add(
        const CatalogIssue(
          'VIDEO_URL_INVALID',
          'أدخل رابط فيديو آمن يبدأ بـ https.',
        ),
      );
    }
  }
  if (draft.published && draft.images.isEmpty) {
    out.add(const CatalogIssue('IMAGE_REQUIRED', 'أضف صورة واحدة على الأقل'));
  }
  if (draft.images.length > 10) {
    out.add(const CatalogIssue('IMAGES_TOO_MANY', 'الحد الأقصى 10 صور للمنتج'));
  }
  if (draft.images.isNotEmpty &&
      !draft.images.any((CatalogEngineImage i) => i.isPrimary)) {
    out.add(
      const CatalogIssue('COVER_REQUIRED', 'حدّد صورة الغلاف', blocking: false),
    );
  }
  if (draft.description.trim().length < 40) {
    out.add(
      const CatalogIssue(
        'DESCRIPTION_SHORT',
        'الوصف أقصر من 40 حرفاً — يقلّل فرص الظهور في البحث',
        blocking: false,
      ),
    );
  }
  return out;
}

int engineCompleteness(CatalogEngineDraft draft) {
  final List<CatalogIssue> blocking = validateEngineDraft(draft)
      .where((CatalogIssue i) => i.blocking)
      .toList();
  final int total = 10;
  final int done = total - blocking.length.clamp(0, total);
  return ((done / total) * 100).round().clamp(0, 100);
}
