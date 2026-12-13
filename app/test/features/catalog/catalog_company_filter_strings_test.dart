import 'package:app/core/localization/app_strings.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Active-company filter exposes Arabic and English keys (R110)', () {
    final ar = AppStrings(const Locale('ar'));
    final en = AppStrings(const Locale('en'));

    expect(ar.catalogFilterCompany, 'الشركة');
    expect(ar.catalogFilterAllCompanies, 'كل الشركات');
    expect(en.catalogFilterCompany, 'Company');
    expect(en.catalogFilterAllCompanies, 'All companies');
    expect(en.direction, TextDirection.ltr);
    expect(ar.direction, TextDirection.rtl);
  });
}
