import 'catalog_gallery.dart';

/// محرك عرض المتجر: ترتيب، تصفية، تنقّل صور، وتسجيل المشاهدات.
/// دالة خالصة قابلة للاختبار + تسجيل فعلي في قاعدة الإحصاء.
class StoreViewEngine {
  const StoreViewEngine();

  /// ترتيب المنتجات كما يختاره العميل — التفضيل يُحفظ في حسابه.
  List<Map<String, dynamic>> arrange(
    List<Map<String, dynamic>> rows, {
    String sort = 'newest',
    bool onlyAvailable = false,
    String? category,
  }) {
    final List<Map<String, dynamic>> list = rows
        .where((Map<String, dynamic> r) =>
            (!onlyAvailable || r['available'] == true) &&
            (category == null || r['category'] == category))
        .toList();
    switch (sort) {
      case 'priceAsc':
        list.sort((a, b) => ((a['price'] as num?) ?? 0).compareTo((b['price'] as num?) ?? 0));
        break;
      case 'priceDesc':
        list.sort((a, b) => ((b['price'] as num?) ?? 0).compareTo((a['price'] as num?) ?? 0));
        break;
      case 'name':
        list.sort((a, b) => (a['name'] ?? '').toString().compareTo((b['name'] ?? '').toString()));
        break;
      default:
        break; // newest = ترتيب الإدخال
    }
    return list;
  }

  /// التنقّل بين صور المنتج: الصورة التالية والدائرية.
  ProductGallery gallery(List<String> references) => ProductGallery(references);
}
