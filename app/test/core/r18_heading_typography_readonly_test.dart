import 'package:app/core/theme/app_theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final dark in [false, true]) {
    test(
      'verified Cairo is limited to main headings in ${dark ? 'dark' : 'light'} theme',
      () {
        final theme = dark ? AppTheme.dark : AppTheme.light;
        expect(theme.textTheme.headlineMedium!.fontFamily, 'Cairo');
        expect(theme.textTheme.titleLarge!.fontFamily, 'Cairo');
        expect(theme.appBarTheme.titleTextStyle!.fontFamily, 'Cairo');
        expect(theme.textTheme.bodyMedium!.fontFamily, 'NotoSansArabic');
        expect(
          theme.filledButtonTheme.style!.textStyle!.resolve({})!.fontFamily,
          'NotoSansArabic',
        );
        expect(
          theme.colorScheme.primary.toARGB32(),
          dark ? 0xFFFFD866 : AberPalette.navy.toARGB32(),
        );
      },
    );
  }
  test('Cairo font and original OFL are available as bundled assets', () async {
    final bytes = await rootBundle.load('assets/fonts/Cairo-Variable.ttf');
    final license = await rootBundle.loadString('assets/fonts/CAIRO-OFL.txt');
    expect(bytes.lengthInBytes, greaterThan(100000));
    expect(license, contains('SIL Open Font License, Version 1.1'));
    expect(license, contains('Copyright 2009 The Cairo Project Authors'));
  });
}
