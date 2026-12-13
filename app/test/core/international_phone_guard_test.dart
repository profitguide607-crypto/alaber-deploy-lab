import 'package:flutter_test/flutter_test.dart';
import 'package:phone_numbers_parser/phone_numbers_parser.dart';
import 'package:app/core/widgets/international_phone_field.dart';

void main() {
  test('رقم اليمن القياسي 785255269 يُحفظ بلا أي صفر مُضاف: +967785255269', () {
    expect(internationalPhone('785255269', IsoCode.YE), '+967785255269');
  });
  test('الصفر البادئ المكتوب من المستخدم يُزال (trunk): 0785255269', () {
    expect(internationalPhone('0785255269', IsoCode.YE), '+967785255269');
  });
  test('بصيغة دولية كاملة: +967785255269 يمر كما هو', () {
    expect(internationalPhone('+967785255269', IsoCode.YE), '+967785255269');
  });
  test('رقم ناقص (8 أرقام) يُرفض صراحةً بلا اختراع صفر: 78525569', () {
    expect(() => internationalPhone('78525569', IsoCode.YE),
        throwsA(isA<FormatException>()));
  });
  test('الرقم السعودي القياسي لا يتأثر', () {
    expect(internationalPhone('0512345678', IsoCode.SA), '+966512345678');
  });
}
