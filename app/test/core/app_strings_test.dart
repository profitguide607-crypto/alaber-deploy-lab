import 'package:app/core/localization/app_strings.dart';
import 'package:app/features/catalog/catalog_admin_strings.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Arabic catalog labels explain internal identifiers, SKU, variants, and price', () {
    final strings = AppStrings(const Locale('ar'));

    expect(strings.slug, 'المعرّف الداخلي للصنف');
    expect(strings.slugHelper, contains('لا يظهر للعميل'));
    expect(strings.sku, 'رمز الصنف (SKU)');
    expect(strings.variantName, 'الوصف أو العبوة');
    expect(strings.unitPrice, 'سعر البيع');
    expect(strings.companyCurrency, 'عملة الشركة');
    expect(strings.productList, 'الأصناف المحفوظة في الكتالوج المحلي');
    expect(
      strings.permissionDescription('screen:cart'),
      contains('لا تمنح وحدها صلاحية تنفيذ عملياتها'),
    );
  });

  test('product editor labels are translated in both supported locales', () {
    final arabic = AppStrings(const Locale('ar'));
    final english = AppStrings(const Locale('en'));

    expect(arabic.productName, 'اسم المنتج');
    expect(arabic.stockValuationNotice, contains('تكلفة المخزون المرجحة'));
    expect(arabic.progressPercent(42), 'اكتمال 42%');
    expect(english.productName, 'Product name');
    expect(english.stockValuationNotice, contains('weighted inventory cost'));
    expect(english.progressPercent(42), '42% complete');
    expect(english.marginSummary('12%', 'YER 100'), 'Margin 12% · net YER 100');
  });
}
