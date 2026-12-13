import 'package:app/core/widgets/international_phone_field.dart';
import 'package:country_picker/country_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_numbers_parser/phone_numbers_parser.dart';

/// R159: صلاحية معرّف الدخول النصي (admin/بريد) في حقل الهاتف الدولي
/// عند تفعيل allowLegacyIdentifier — يمنع رجوع علة حجب الدخول.
void main() {
  testWidgets('sign-in identifier validator accepts legacy identifier (R159)', (
    t,
  ) async {
    await t.pumpWidget(MaterialApp(
      localizationsDelegates: const [CountryLocalizations.delegate],
      home: Scaffold(
        body: InternationalPhoneField(
          controller: TextEditingController(),
          country: IsoCode.YE,
          onCountry: (_) {},
          label: 'الهاتف أو البريد',
          allowEmail: true,
          allowLegacyIdentifier: true,
        ),
      ),
    ));
    await t.pump();
    final validator =
        t.widget<TextFormField>(find.byType(TextFormField).first).validator!;
    expect(validator('admin'), isNull, reason: 'legacy identifier must pass');
    expect(validator('owner@example.com'), isNull);
    expect(validator('+967771000000'), isNull);
    expect(validator(''), isNotNull);
  });
}
