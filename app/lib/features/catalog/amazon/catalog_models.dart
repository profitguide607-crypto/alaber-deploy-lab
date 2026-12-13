/// Amazon-style catalog domain for the AlABER storefront.
/// Pure Dart (no Flutter) so every rule is unit-testable and reusable by
/// both the admin editor and the storefront filters.
library;

enum AttributeKind { text, number, select, multiSelect, boolean, date }

AttributeKind attributeKindFromWire(String value) {
  switch (value.trim().toLowerCase()) {
    case 'number':
      return AttributeKind.number;
    case 'select':
      return AttributeKind.select;
    case 'multiselect':
    case 'multi_select':
      return AttributeKind.multiSelect;
    case 'boolean':
      return AttributeKind.boolean;
    case 'date':
      return AttributeKind.date;
    default:
      return AttributeKind.text;
  }
}

const Map<AttributeKind, String> attributeKindLabelAr = {
  AttributeKind.text: 'نص',
  AttributeKind.number: 'رقم',
  AttributeKind.select: 'اختيار واحد',
  AttributeKind.multiSelect: 'اختيار متعدد',
  AttributeKind.boolean: 'نعم/لا',
  AttributeKind.date: 'تاريخ',
};

class AttributeDef {
  const AttributeDef({
    required this.code,
    required this.label,
    this.kind = AttributeKind.text,
    this.required = false,
    this.filterable = true,
    this.options = const <String>[],
    this.groupLabel = '',
  });

  final String code;
  final String label;
  final AttributeKind kind;
  final bool required;
  final bool filterable;
  final List<String> options;
  final String groupLabel;

  bool get hasOptions => options.isNotEmpty;

  @override
  String toString() => 'AttributeDef($code, $kind, required=$required)';
}

class ProductTypeDef {
  const ProductTypeDef({
    required this.id,
    required this.name,
    this.slug = '',
    this.parentId,
    this.icon = '',
    this.attributes = const <AttributeDef>[],
  });

  final String id;
  final String name;
  final String slug;
  final String? parentId;
  final String icon;
  final List<AttributeDef> attributes;

  bool get isRoot => parentId == null || parentId!.isEmpty;

  List<AttributeDef> get requiredAttributes =>
      attributes.where((AttributeDef a) => a.required).toList(growable: false);

  List<AttributeDef> get filterableAttributes =>
      attributes.where((AttributeDef a) => a.filterable).toList(growable: false);

  static List<ProductTypeDef> roots(List<ProductTypeDef> all) =>
      all.where((ProductTypeDef t) => t.isRoot).toList(growable: false);

  static List<ProductTypeDef> childrenOf(List<ProductTypeDef> all, String parentId) =>
      all.where((ProductTypeDef t) => t.parentId == parentId).toList(growable: false);

  /// Case-insensitive match on name + slug, used by the type browser search box.
  bool matches(String query) {
    final String q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return name.toLowerCase().contains(q) || slug.toLowerCase().contains(q);
  }
}

class AlbumImageItem {
  const AlbumImageItem({
    required this.id,
    required this.storageKey,
    this.altText = '',
    this.position = 0,
    this.isPrimary = false,
    this.width,
    this.height,
  });

  final String id;
  final String storageKey;
  final String altText;
  final int position;
  final bool isPrimary;
  final int? width;
  final int? height;

  AlbumImageItem copyWith({
    String? storageKey,
    String? altText,
    int? position,
    bool? isPrimary,
  }) {
    return AlbumImageItem(
      id: id,
      storageKey: storageKey ?? this.storageKey,
      altText: altText ?? this.altText,
      position: position ?? this.position,
      isPrimary: isPrimary ?? this.isPrimary,
      width: width,
      height: height,
    );
  }

  @override
  String toString() => 'AlbumImageItem($id, pos=$position, cover=$isPrimary)';
}

/// Album invariants mirror the server (`x7_album_images`): at most ten images,
/// exactly one cover, contiguous positions starting at 0.
class AlbumRules {
  const AlbumRules._();

  static const int maxImages = 10;
  static const int minImages = 1;

  static List<AlbumImageItem> normalize(List<AlbumImageItem> input) {
    final List<AlbumImageItem> sorted = List<AlbumImageItem>.from(input)
      ..sort((AlbumImageItem a, AlbumImageItem b) => a.position.compareTo(b.position));
    final List<AlbumImageItem> capped = sorted.take(maxImages).toList();
    final int primaryIndex = capped.indexWhere((AlbumImageItem i) => i.isPrimary);
    final int keep = primaryIndex < 0 ? (capped.isEmpty ? -1 : 0) : primaryIndex;
    final List<AlbumImageItem> out = <AlbumImageItem>[];
    for (int i = 0; i < capped.length; i++) {
      out.add(capped[i].copyWith(position: i, isPrimary: i == keep));
    }
    return out;
  }

  static List<AlbumImageItem> add(List<AlbumImageItem> current, AlbumImageItem item) {
    if (current.length >= maxImages) return normalize(current);
    final List<AlbumImageItem> next = List<AlbumImageItem>.from(current)
      ..add(item.copyWith(position: current.length, isPrimary: current.isEmpty));
    return normalize(next);
  }

  static List<AlbumImageItem> remove(List<AlbumImageItem> current, String id) {
    final List<AlbumImageItem> next =
        current.where((AlbumImageItem i) => i.id != id).toList(growable: false);
    return normalize(next);
  }

  static List<AlbumImageItem> promoteCover(List<AlbumImageItem> current, String id) {
    final List<AlbumImageItem> next = current
        .map((AlbumImageItem i) => i.copyWith(isPrimary: i.id == id))
        .toList(growable: false);
    return normalize(next);
  }

  static List<AlbumImageItem> reorder(List<AlbumImageItem> current, int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= current.length) return normalize(current);
    final List<AlbumImageItem> work = List<AlbumImageItem>.from(current);
    int target = newIndex;
    if (target > oldIndex) target -= 1;
    if (target < 0) target = 0;
    if (target >= work.length) target = work.length - 1;
    final AlbumImageItem moved = work.removeAt(oldIndex);
    work.insert(target, moved);
    // Positions are re-derived from list order; normalize() sorts by position,
    // so leaving the old numbers would silently undo the move.
    final List<AlbumImageItem> resequenced = <AlbumImageItem>[
      for (int i = 0; i < work.length; i++) work[i].copyWith(position: i),
    ];
    return normalize(resequenced);
  }

  static AlbumImageItem? cover(List<AlbumImageItem> items) {
    for (final AlbumImageItem i in items) {
      if (i.isPrimary) return i;
    }
    return items.isEmpty ? null : items.first;
  }
}

class ValidationIssue {
  const ValidationIssue(this.field, this.code, this.message, {this.blocking = true});

  final String field;
  final String code;
  final String message;
  final bool blocking;

  @override
  String toString() => '$code:$field ($message)';
}

class CatalogDraft {
  CatalogDraft({
    this.title = '',
    this.typeId = '',
    this.sku = '',
    this.priceMinor = 0,
    this.stockQty = 0,
    this.weightG,
    this.description = '',
    List<AlbumImageItem> images = const <AlbumImageItem>[],
    Map<String, String> attributes = const <String, String>{},
    this.published = false,
  })  : images = AlbumRules.normalize(images),
        attributes = Map<String, String>.from(attributes);

  final String title;
  final String typeId;
  final String sku;
  final int priceMinor;
  final int stockQty;
  final int? weightG;
  final String description;
  final List<AlbumImageItem> images;
  final Map<String, String> attributes;
  final bool published;

  CatalogDraft copyWith({
    String? title,
    String? typeId,
    String? sku,
    int? priceMinor,
    int? stockQty,
    int? weightG,
    String? description,
    List<AlbumImageItem>? images,
    Map<String, String>? attributes,
    bool? published,
  }) {
    return CatalogDraft(
      title: title ?? this.title,
      typeId: typeId ?? this.typeId,
      sku: sku ?? this.sku,
      priceMinor: priceMinor ?? this.priceMinor,
      stockQty: stockQty ?? this.stockQty,
      weightG: weightG ?? this.weightG,
      description: description ?? this.description,
      images: images ?? this.images,
      attributes: attributes ?? this.attributes,
      published: published ?? this.published,
    );
  }
}

/// Blocking issues stop publishing; warnings do not (Amazon-style soft checks).
class CatalogRules {
  const CatalogRules._();

  static const int minTitleLength = 3;
  static const int maxTitleLength = 120;

  static List<ValidationIssue> validate(CatalogDraft draft, {ProductTypeDef? type}) {
    final List<ValidationIssue> issues = <ValidationIssue>[];
    final String title = draft.title.trim();

    if (title.isEmpty) {
      issues.add(const ValidationIssue('title', 'TITLE_REQUIRED', 'اسم المنتج مطلوب'));
    } else if (title.length < minTitleLength) {
      issues.add(const ValidationIssue(
          'title', 'TITLE_TOO_SHORT', 'اسم المنتج قصير جدًا (٣ أحرف على الأقل)'));
    } else if (title.length > maxTitleLength) {
      issues.add(const ValidationIssue(
          'title', 'TITLE_TOO_LONG', 'اسم المنتج أطول من الحد المسموح'));
    }

    // التصنيف اختياري بالكامل: المسؤول ينشئ تصنيفاته أو يترك المنتج بلا تصنيف.
    // إجباره كان يمنع نشر أي منتج في شركة لم تنشئ شجرة تصنيفات بعد.

    if (draft.priceMinor <= 0) {
      issues.add(const ValidationIssue('price', 'PRICE_INVALID', 'السعر يجب أن يكون أكبر من صفر'));
    }

    if (draft.stockQty < 0) {
      issues.add(const ValidationIssue('stock', 'STOCK_INVALID', 'الكمية لا تكون سالبة'));
    }

    if (draft.weightG != null && draft.weightG! <= 0) {
      issues.add(const ValidationIssue('weight', 'WEIGHT_INVALID', 'الوزن يجب أن يكون أكبر من صفر'));
    }

    if (draft.images.length < AlbumRules.minImages) {
      issues.add(const ValidationIssue(
          'images', 'IMAGES_REQUIRED', 'أضف صورة واحدة على الأقل للألبوم'));
    }

    if (draft.images.length > AlbumRules.maxImages) {
      issues.add(const ValidationIssue(
          'images', 'IMAGES_TOO_MANY', 'الحد الأقصى ${AlbumRules.maxImages} صور للمنتج'));
    }

    if (draft.images.isNotEmpty && AlbumRules.cover(draft.images) == null) {
      issues.add(const ValidationIssue('images', 'COVER_MISSING', 'اختر صورة الغلاف'));
    }

    final Set<int> positions =
        draft.images.map((AlbumImageItem i) => i.position).toSet();
    if (positions.length != draft.images.length) {
      issues.add(const ValidationIssue('images', 'POSITION_DUPLICATE', 'ترتيب صور الألبوم مكرر'));
    }

    for (final AlbumImageItem image in draft.images) {
      if (image.altText.trim().isEmpty) {
        issues.add(ValidationIssue(
          'images.${image.id}',
          'ALT_TEXT_MISSING',
          'أضف وصفًا للصورة (يُحسّن الظهور في البحث)',
          blocking: false,
        ));
      }
    }

    if (draft.published && type != null) {
      for (final AttributeDef def in type.requiredAttributes) {
        final String value = (draft.attributes[def.code] ?? '').trim();
        if (value.isEmpty) {
          issues.add(ValidationIssue(
            'attributes.${def.code}',
            'ATTRIBUTE_REQUIRED',
            'الخاصية «${def.label}» مطلوبة لنشر هذا النوع',
          ));
        }
      }
    }

    if (draft.published && draft.description.trim().length < 10) {
      issues.add(const ValidationIssue(
        'description',
        'DESCRIPTION_SHORT',
        'أضف وصفًا أطول قبل النشر (تحسين محركات البحث)',
        blocking: false,
      ));
    }

    return List<ValidationIssue>.unmodifiable(issues);
  }

  static bool canPublish(CatalogDraft draft, {ProductTypeDef? type}) =>
      !validate(draft, type: type).any((ValidationIssue i) => i.blocking);

  /// Amazon-style completeness score used by the editor progress ring.
  static int completeness(CatalogDraft draft, {ProductTypeDef? type}) {
    int score = 0;
    if (draft.title.trim().length >= minTitleLength) score += 25;
    if (draft.typeId.trim().isNotEmpty) score += 15;
    if (draft.priceMinor > 0) score += 15;
    if (draft.images.isNotEmpty) score += 20;
    if (draft.images.length >= 3) score += 5;
    if (draft.attributes.isNotEmpty) score += 10;
    if (draft.description.trim().length >= 10) score += 5;
    if (draft.sku.trim().isNotEmpty) score += 5;
    return score > 100 ? 100 : score;
  }
}

enum OfferKind { percentage, fixed, bundle, freeShipping }

class OfferRule {
  const OfferRule({
    required this.kind,
    this.valueBp = 0,
    this.amountMinor = 0,
    this.minQuantity = 1,
    this.active = true,
  });

  final OfferKind kind;
  final int valueBp;
  final int amountMinor;
  final int minQuantity;
  final bool active;
}

class OfferMath {
  const OfferMath._();

  /// Cheapest price a buyer can get, in minor units. Never returns < 0.
  static int bestUnitPrice(int basePriceMinor, List<OfferRule> offers, {int quantity = 1}) {
    int best = basePriceMinor;
    for (final OfferRule offer in offers) {
      if (!offer.active) continue;
      if (quantity < offer.minQuantity) continue;
      int candidate = basePriceMinor;
      switch (offer.kind) {
        case OfferKind.percentage:
          candidate = basePriceMinor - (basePriceMinor * offer.valueBp ~/ 10000);
          break;
        case OfferKind.fixed:
          candidate = basePriceMinor - offer.amountMinor;
          break;
        case OfferKind.bundle:
          candidate = basePriceMinor - (offer.amountMinor ~/ (offer.minQuantity <= 0 ? 1 : offer.minQuantity));
          break;
        case OfferKind.freeShipping:
          continue;
      }
      if (candidate < 0) candidate = 0;
      if (candidate < best) best = candidate;
    }
    return best;
  }

  static String discountLabel(int basePriceMinor, int bestPriceMinor) {
    if (basePriceMinor <= 0 || bestPriceMinor >= basePriceMinor) return '';
    final int percent = ((basePriceMinor - bestPriceMinor) * 100) ~/ basePriceMinor;
    return 'وفّر $percent%';
  }
}


/// Starter taxonomy so the browser and editor are usable before an admin
/// defines types. Mirrors the server seed in `x7_product_types`.
const List<ProductTypeDef> starterProductTypes = <ProductTypeDef>[
  ProductTypeDef(
    id: 't-grocery',
    name: 'مواد غذائية',
    slug: 'grocery',
    icon: '🛒',
    attributes: <AttributeDef>[
      AttributeDef(code: 'brand', label: 'الماركة', required: true),
      AttributeDef(code: 'weight', label: 'الوزن', kind: AttributeKind.number),
      AttributeDef(code: 'expiry', label: 'تاريخ الانتهاء', kind: AttributeKind.date),
      AttributeDef(code: 'halal', label: 'حلال', kind: AttributeKind.boolean),
    ],
  ),
  ProductTypeDef(
    id: 't-grocery-beverages',
    name: 'مشروبات',
    slug: 'beverages',
    parentId: 't-grocery',
    attributes: <AttributeDef>[
      AttributeDef(code: 'volume', label: 'الحجم', kind: AttributeKind.select,
          options: <String>['250 مل', '500 مل', '1 لتر', '2 لتر']),
      AttributeDef(code: 'flavor', label: 'النكهة',
          kind: AttributeKind.select, options: <String>['عادي', 'فراولة', 'ليمون']),
    ],
  ),
  ProductTypeDef(
    id: 't-electronics',
    name: 'إلكترونيات',
    slug: 'electronics',
    icon: '🔌',
    attributes: <AttributeDef>[
      AttributeDef(code: 'brand', label: 'الماركة', required: true),
      AttributeDef(code: 'warranty_months', label: 'الضمان (شهر)', kind: AttributeKind.number),
      AttributeDef(code: 'color', label: 'اللون',
          kind: AttributeKind.multiSelect, options: <String>['أسود', 'أبيض', 'أزرق']),
    ],
  ),
  ProductTypeDef(
    id: 't-home',
    name: 'منزل ومطبخ',
    slug: 'home',
    icon: '🏠',
    attributes: <AttributeDef>[
      AttributeDef(code: 'material', label: 'الخامة', required: true),
      AttributeDef(code: 'capacity', label: 'السعة', kind: AttributeKind.number),
    ],
  ),
];
