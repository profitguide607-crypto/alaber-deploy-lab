import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/catalog/catalog_money.dart';

void main() {
  test('YER يعرض القيمة كما أُدخلت بلا كسور ولا ×100', () {
    const CatalogMoney price = CatalogMoney(15000, 'YER');
    expect(price.format(), '15,000 ر.ي');
    expect(price.editable, '15,000');
    expect(price.amount, 15000);
    expect(price.decimals, 0);
  });

  test('parse لا يضرب ولا يقسم', () {
    expect(CatalogMoney.parse('15000', 'YER').amount, 15000);
    expect(CatalogMoney.parse('15,000', 'YER').amount, 15000);
    expect(CatalogMoney.parse(' 1 850 ', 'YER').amount, 1850);
    expect(CatalogMoney.parse('', 'YER').amount, 0);
  });

  test('JOD ثلاث خانات عشرية', () {
    expect(CatalogMoney.parse('12.5', 'JOD').format(), '12.500 د.أ');
  });

  test('الجمع بعملتين مختلفتين مرفوض', () {
    const CatalogMoney a = CatalogMoney(100, 'YER');
    expect(() => a + const CatalogMoney(1, 'USD'), throwsArgumentError);
  });

  test('التحويل لا يغيّر سعر الكتالوج — يعيد مبلغاً جديداً فقط', () {
    const CatalogMoney yer = CatalogMoney(15000, 'YER');
    final CatalogMoney usd = yer.convertTo('USD', 0.0019);
    // 15,000 × 0.0019 = 28.50 دولار → تُخزَّن 2850 بوحدتين عشريتين (28.50)
    expect(usd.amount, 2850);
    expect(usd.format(), '28.50 \$');
    expect(yer.format(), '15,000 ر.ي');
  });

  test('الضرب بالكمية دقيق', () {
    expect(const CatalogMoney(1500, 'YER').times(3).amount, 4500);
  });
}
