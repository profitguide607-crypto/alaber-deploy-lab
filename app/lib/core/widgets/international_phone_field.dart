import 'package:country_picker/country_picker.dart';
import 'package:flutter/material.dart';
import 'package:phone_numbers_parser/phone_numbers_parser.dart';

/// The country is a selection, not a length rule. Persist only E.164.
String internationalPhone(String raw, IsoCode country, {bool mobile = true}) {
  var input = raw.trim().replaceAllMapped(RegExp('[٠-٩۰-۹]'), (match) {
    final unit = match[0]!.codeUnitAt(0);
    return '${unit >= 0x6f0 ? unit - 0x6f0 : unit - 0x660}';
  });
  if (!RegExp(r'^\+?[0-9 ()-]{1,32}$').hasMatch(input)) {
    throw const FormatException('invalid_phone');
  }
  input = input.replaceAll(RegExp(r'[ ()-]'), '');
  if (input.startsWith('00')) input = '+${input.substring(2)}';
  PhoneNumber parse(String text) =>
      PhoneNumber.parse(text, callerCountry: country);
  bool valid(PhoneNumber value) =>
      value.isValid(type: mobile ? PhoneNumberType.mobile : null);
  final number = parse(input);
  if (valid(number)) {
    // بعض المناطق تُدخل بادئة trunk (صفر) عند تفسير رقم قصير — نمنع
    // إضافة صفر لم يكتبه المستخدم: 78525569 يجب ألا تصبح 0XXXXXXXX.
    final nsn = number.nsn;
    if (!input.startsWith('0') && nsn.startsWith('0')) {
      final stripped = PhoneNumber(isoCode: country, nsn: nsn.substring(1));
      if (valid(stripped)) return stripped.international;
    }
    return number.international;
  }
  // Accept pasting a legacy full number without the +, only if its dialing
  // prefix matches the chosen country and the national interpretation failed.
  final prefix = PhoneNumber(isoCode: country, nsn: '').countryCode;
  if (input.startsWith(prefix)) {
    final pasted = parse('+$input');
    if (valid(pasted) && pasted.countryCode == prefix) {
      return pasted.international;
    }
  }
  throw const FormatException('invalid_phone');
}

class InternationalPhoneField extends StatelessWidget {
  const InternationalPhoneField({
    super.key,
    required this.controller,
    required this.country,
    required this.onCountry,
    required this.label,
    this.enabled = true,
    this.allowEmail = false,
    this.allowLegacyIdentifier = false,
    this.optional = false,
    this.mobile = true,
    this.validator,
    this.fieldKey,
  });
  final TextEditingController controller;
  final IsoCode country;
  final ValueChanged<IsoCode> onCountry;
  final String label;
  final bool enabled, allowEmail, optional, mobile, allowLegacyIdentifier;
  final FormFieldValidator<String>? validator;
  final Key? fieldKey;

  @override
  Widget build(BuildContext context) {
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    final code = PhoneNumber(isoCode: country, nsn: '').countryCode;
    return TextFormField(
      key: fieldKey,
      controller: controller,
      enabled: enabled,
      textDirection: TextDirection.ltr,
      keyboardType: allowEmail
          ? TextInputType.emailAddress
          : TextInputType.phone,
      autofillHints: [
        allowEmail
            ? AutofillHints.username
            : AutofillHints.telephoneNumberNational,
      ],
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: TextButton(
          onPressed: !enabled
              ? null
              : () => showCountryPicker(
                  context: context,
                  showPhoneCode: true,
                  favorite: [country.name],
                  onSelect: (selected) {
                    for (final iso in IsoCode.values) {
                      if (iso.name == selected.countryCode) {
                        onCountry(iso);
                        break;
                      }
                    }
                  },
                ),
          child: Semantics(
            label: ar
                ? 'اختيار الدولة، ${country.name}'
                : 'Select country, ${country.name}',
            child: Text('+$code ▾', textDirection: TextDirection.ltr),
          ),
        ),
      ),
      validator: (value) {
        final raw = value?.trim() ?? '';
        if (optional && raw.isEmpty) return null;
        if (allowLegacyIdentifier && raw.isNotEmpty) return null;
        if (allowEmail && raw.contains('@')) return validator?.call(raw);
        try {
          final normalized = internationalPhone(raw, country, mobile: mobile);
          return validator?.call(normalized);
        } catch (_) {
          return ar
              ? 'تحقق من البلد ورقم الهاتف'
              : 'Check country and phone number';
        }
      },
    );
  }
}
