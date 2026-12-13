import 'package:flutter/foundation.dart';

/// حالة المخزون المشتقة — تُحسب ولا تُخزَّن، حتى لا تتناقض مع الكمية.
enum CatalogStockState { inStock, lowStock, outOfStock }

/// حالة النشر كما يراها العميل.
enum CatalogPublishState { published, hidden, draft }

enum CatalogSortField { name, price, stock, updated }

/// صف كتالوج مستقل عن مصدر البيانات: يُبنى من سجل محلي أو من الشبكة.
@immutable
class CatalogRow {
  const CatalogRow({
    required this.id,
    required this.name,
    required this.sku,
    required this.priceMinor,
    required this.stock,
    required this.categoryId,
    required this.state,
    this.updatedAtMs = 0,
  });

  final String id;
  final String name;
  final String sku;
  final int priceMinor;
  final int stock;
  final String categoryId;
  final CatalogPublishState state;
  final int updatedAtMs;

  static const int lowStockThreshold = 5;

  CatalogStockState get stockState {
    if (stock <= 0) return CatalogStockState.outOfStock;
    if (stock <= lowStockThreshold) return CatalogStockState.lowStock;
    return CatalogStockState.inStock;
  }

  CatalogRow copyWith({
    String? name,
    int? priceMinor,
    int? stock,
    String? categoryId,
    CatalogPublishState? state,
  }) => CatalogRow(
    id: id,
    name: name ?? this.name,
    sku: sku,
    priceMinor: priceMinor ?? this.priceMinor,
    stock: stock ?? this.stock,
    categoryId: categoryId ?? this.categoryId,
    state: state ?? this.state,
    updatedAtMs: updatedAtMs,
  );

  /// قراءة دفاعية من سجل محلي غير مضمون المفاتيح — لا تفترض اسماً واحداً.
  static CatalogRow fromRecord(Map<String, dynamic> record, {int index = 0}) {
    String text(List<String> keys, String fallback) {
      for (final key in keys) {
        final value = record[key];
        if (value is String && value.trim().isNotEmpty) return value.trim();
      }
      return fallback;
    }

    int number(List<String> keys, int fallback) {
      for (final key in keys) {
        final value = record[key];
        if (value is int) return value;
        if (value is num) return value.round();
        if (value is String) {
          final parsed = int.tryParse(value.replaceAll(',', '').trim());
          if (parsed != null) return parsed;
        }
      }
      return fallback;
    }

    final rawState = text(['state', 'status', 'publishState'], 'draft');
    final state = switch (rawState.toLowerCase()) {
      'published' || 'نشط' || 'منشور' => CatalogPublishState.published,
      'hidden' || 'مخفي' || 'مسود' => CatalogPublishState.hidden,
      _ => CatalogPublishState.draft,
    };

    final id = text(['id', 'sku', 'productId'], 'row-$index');
    return CatalogRow(
      id: id,
      name: text(['nameAr', 'name', 'title', 'displayName'], id),
      sku: text(['sku', 'code'], id),
      priceMinor: number(['priceMinor', 'price', 'salePriceMinor'], 0),
      stock: number(['stock', 'quantity', 'qty', 'onHand'], 0),
      categoryId: text(['categoryId', 'category', 'typeId'], ''),
      state: state,
      updatedAtMs: number(['updatedAtMs', 'updatedAt'], 0),
    );
  }
}

/// حالة الفلترة والفرز والترقيم — كائن واحد لا يتبدد بين ستة ملفات.
@immutable
class CatalogFilterState {
  const CatalogFilterState({
    this.query = '',
    this.categories = const <String>{},
    this.stock = const <CatalogStockState>{},
    this.publish = const <CatalogPublishState>{},
    this.minPriceMinor,
    this.maxPriceMinor,
    this.sortField = CatalogSortField.name,
    this.sortDescending = false,
    this.page = 0,
    this.pageSize = 24,
  });

  final String query;
  final Set<String> categories;
  final Set<CatalogStockState> stock;
  final Set<CatalogPublishState> publish;
  final int? minPriceMinor;
  final int? maxPriceMinor;
  final CatalogSortField sortField;
  final bool sortDescending;
  final int page;
  final int pageSize;

  bool get hasActiveFilters =>
      query.trim().isNotEmpty ||
      categories.isNotEmpty ||
      stock.isNotEmpty ||
      publish.isNotEmpty ||
      minPriceMinor != null ||
      maxPriceMinor != null;

  CatalogFilterState copyWith({
    String? query,
    Set<String>? categories,
    Set<CatalogStockState>? stock,
    Set<CatalogPublishState>? publish,
    int? minPriceMinor,
    int? maxPriceMinor,
    bool clearPrice = false,
    CatalogSortField? sortField,
    bool? sortDescending,
    int? page,
    int? pageSize,
  }) => CatalogFilterState(
    query: query ?? this.query,
    categories: categories ?? this.categories,
    stock: stock ?? this.stock,
    publish: publish ?? this.publish,
    minPriceMinor: clearPrice ? null : (minPriceMinor ?? this.minPriceMinor),
    maxPriceMinor: clearPrice ? null : (maxPriceMinor ?? this.maxPriceMinor),
    sortField: sortField ?? this.sortField,
    sortDescending: sortDescending ?? this.sortDescending,
    page: page ?? this.page,
    pageSize: pageSize ?? this.pageSize,
  );

  /// أي تغيير في معايير الفلترة يعيد الترقيم إلى الصفحة الأولى.
  CatalogFilterState resetPage() => copyWith(page: 0);
}

/// فلترة + فرز نقيّة بلا آثار جانبية — قابلة للاختبار وحدها.
List<CatalogRow> applyCatalogFilters(
  List<CatalogRow> rows,
  CatalogFilterState filter,
) {
  final needle = filter.query.trim().toLowerCase();
  final filtered = rows.where((row) {
    if (needle.isNotEmpty) {
      final haystack = '${row.name} ${row.sku}'.toLowerCase();
      if (!haystack.contains(needle)) return false;
    }
    if (filter.categories.isNotEmpty && !filter.categories.contains(row.categoryId)) {
      return false;
    }
    if (filter.stock.isNotEmpty && !filter.stock.contains(row.stockState)) return false;
    if (filter.publish.isNotEmpty && !filter.publish.contains(row.state)) return false;
    final min = filter.minPriceMinor;
    if (min != null && row.priceMinor < min) return false;
    final max = filter.maxPriceMinor;
    if (max != null && row.priceMinor > max) return false;
    return true;
  }).toList();

  int compare(CatalogRow a, CatalogRow b) {
    final result = switch (filter.sortField) {
      CatalogSortField.name => a.name.compareTo(b.name),
      CatalogSortField.price => a.priceMinor.compareTo(b.priceMinor),
      CatalogSortField.stock => a.stock.compareTo(b.stock),
      CatalogSortField.updated => a.updatedAtMs.compareTo(b.updatedAtMs),
    };
    return filter.sortDescending ? -result : result;
  }

  filtered.sort(compare);
  return filtered;
}

int catalogPageCount(int total, int pageSize) {
  if (pageSize <= 0) return 1;
  if (total <= 0) return 1;
  return ((total - 1) ~/ pageSize) + 1;
}

List<CatalogRow> catalogPageSlice(
  List<CatalogRow> rows,
  CatalogFilterState filter,
) {
  final pages = catalogPageCount(rows.length, filter.pageSize);
  final page = filter.page.clamp(0, pages - 1);
  final start = page * filter.pageSize;
  if (start >= rows.length) return const <CatalogRow>[];
  final end = (start + filter.pageSize).clamp(0, rows.length);
  return rows.sublist(start, end);
}

Set<String> toggleCatalogSelection(Set<String> current, String id) {
  final next = Set<String>.from(current);
  if (!next.remove(id)) next.add(id);
  return next;
}

/// تحديث سعر جماعي: نسبة أو مبلغ ثابت، بلا نزول تحت الصفر.
int applyBulkPrice(int priceMinor, {int? percent, int? deltaMinor}) {
  var value = priceMinor;
  if (percent != null) value = (value * (100 + percent) / 100).round();
  if (deltaMinor != null) value += deltaMinor;
  return value < 0 ? 0 : value;
}

@immutable
class PublishReadiness {
  const PublishReadiness({required this.blockers, required this.warnings});
  final List<String> blockers;
  final List<String> warnings;
  bool get canPublish => blockers.isEmpty;
}

/// قائمة تحقق قبل النشر — نفس القواعد تُستخدم في الواجهة وفي الاختبارات.
PublishReadiness evaluatePublishReadiness({
  required String? nameAr,
  required int priceMinor,
  required String? categoryId,
  required String? descriptionAr,
  required int albumImageCount,
  required String? coverImageId,
  int minimumDescriptionLength = 40,
}) {
  final blockers = <String>[];
  final warnings = <String>[];
  if ((nameAr ?? '').trim().isEmpty) blockers.add('اسم المنتج مطلوب');
  if (priceMinor <= 0) blockers.add('السعر يجب أن يكون أكبر من صفر');
  if ((categoryId ?? '').trim().isEmpty) blockers.add('التصنيف مطلوب');
  if (albumImageCount <= 0 || (coverImageId ?? '').trim().isEmpty) {
    blockers.add('صورة غلاف مطلوبة داخل الألبوم');
  }
  final description = (descriptionAr ?? '').trim();
  if (description.isEmpty) {
    warnings.add('الوصف فارغ — يُنصح بوصف تسويقي');
  } else if (description.length < minimumDescriptionLength) {
    warnings.add('الوصف قصير (أقل من $minimumDescriptionLength حرفاً)');
  }
  if (albumImageCount > 0 && albumImageCount < 3) {
    warnings.add('ألبوم بأقل من ثلاث صور يقلّل التحويل');
  }
  return PublishReadiness(blockers: blockers, warnings: warnings);
}
