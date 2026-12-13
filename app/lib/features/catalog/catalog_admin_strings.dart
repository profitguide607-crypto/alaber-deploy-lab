import '../../core/localization/app_strings.dart';

extension CatalogAdminStrings on AppStrings {
  String get productList =>
      _t('الأصناف المحفوظة في الكتالوج المحلي', 'Locally saved catalog items');
  String get noProducts => _t('لا توجد أصناف مطابقة', 'No matching products');
  String get searchProducts =>
      _t('ابحث بالاسم أو SKU أو المعرّف', 'Search by name, SKU or slug');
  String get catalogImportExport =>
      _t('استيراد وتصدير الأصناف — Excel وCSV', 'Catalog import/export — Excel and CSV');
  String get catalogImport => _t('استيراد', 'Import');
  String get catalogExport => _t('تصدير', 'Export');
  String catalogImportCompleted(int count) =>
      _t('تم استيراد $count صنفاً وحفظه للمزامنة', '$count products imported and queued for sync');
  String get catalogImportError => _t('تعذر قراءة ملف الاستيراد', 'Could not read the import file');
  String get catalogExportCompleted => _t('تم تصدير ملف الأصناف', 'Catalog export saved');
  String get catalogExportError => _t('تعذر تصدير ملف الأصناف', 'Could not export the catalog');
  String get editProductDetails => _t('تعديل بيانات الصنف', 'Edit product details');
  String get saveChanges => _t('حفظ التغييرات', 'Save changes');
  String get productUpdated => _t(
    'تم حفظ بيانات الصنف على السيرفر',
    'Product details saved on the server',
  );
  String productStatus(String status) => switch (status) {
    'active' => _t('منشور', 'Published'),
    'draft' => _t('مسودة', 'Draft'),
    'archived' => _t('مؤرشف', 'Archived'),
    _ => status,
  };

  String _t(String arabic, String english) => isArabic ? arabic : english;
}
