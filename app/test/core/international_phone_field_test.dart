import 'package:app/core/widgets/international_phone_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_numbers_parser/phone_numbers_parser.dart';

void main() {
  test('national, Arabic digits and pasted formats produce one Yemeni E.164 number', () {
    for (final value in [
      '770123456',
      '٧٧٠١٢٣٤٥٦',
      '+967 770 123 456',
      '00967770123456',
      '967770123456',
    ]) {
      expect(internationalPhone(value, IsoCode.YE), '+967770123456');
    }
  });
  test('national trunk prefixes are recognized in other countries', () {
    expect(internationalPhone('0501234567', IsoCode.SA), '+966501234567');
    expect(internationalPhone('07111111111', IsoCode.GB), '+447111111111');
  });
  test(
    'short, malformed and fixed-line inputs are not valid mobile contacts',
    () {
      for (final value in ['123', '770abc456', '+442079460018']) {
        expect(
          () => internationalPhone(value, IsoCode.YE),
          throwsA(isA<FormatException>()),
        );
      }
      expect(
        internationalPhone('+442079460018', IsoCode.GB, mobile: false),
        '+442079460018',
      );
    },
  );
  testWidgets(
    'country picker is visibly accessible and selection changes dialing prefix',
    (tester) async {
      final input = TextEditingController();
      addTearDown(input.dispose);
      var country = IsoCode.YE;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, update) => InternationalPhoneField(
                controller: input,
                country: country,
                onCountry: (value) => update(() => country = value),
                label: 'Phone',
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('+967 ▾'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Saudi Arabia');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Saudi Arabia', findRichText: true).last);
      await tester.pumpAndSettle();
      expect(country, IsoCode.SA);
      expect(find.text('+966 ▾'), findsOneWidget);
    },
  );
}
