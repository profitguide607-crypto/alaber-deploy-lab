import 'package:flutter/services.dart';

/// Storage precision and visual precision are separate. Never round balances
/// merely because a user changes a presentation preference.
abstract final class FinancialNumbers {
  static String normalize(String text) {
    const arabic = '٠١٢٣٤٥٦٧٨٩', persian = '۰۱۲۳۴۵۶۷۸۹';
    final out = StringBuffer();
    for (final rune in text.runes) {
      final c = String.fromCharCode(rune);
      final a = arabic.indexOf(c), p = persian.indexOf(c);
      out.write(
        a >= 0
            ? '$a'
            : p >= 0
            ? '$p'
            : c == '٫'
            ? '.'
            : c,
      );
    }
    return out.toString().trim();
  }

  static int parseMinor(String text, int digits) {
    if (digits < 0 || digits > 4) {
      throw const FormatException('currency_precision_invalid');
    }
    final raw = normalize(text);
    if (!RegExp(digits == 0 ? r'^\d+$' : '^\\d+(?:\\.\\d{1,$digits})?\$')
        .hasMatch(raw)) {
      throw const FormatException('amount_invalid');
    }
    final parts = raw.split('.');
    final amount =
        BigInt.parse(parts[0]) * BigInt.from(10).pow(digits) +
        (parts.length == 1
            ? BigInt.zero
            : BigInt.parse(parts[1].padRight(digits, '0')));
    if (amount > BigInt.from(9007199254740991)) {
      throw const FormatException('amount_out_of_range');
    }
    return amount.toInt();
  }

  static String formatMinor(int minor, int digits, {bool trimZeros = true}) {
    if (digits < 0 || digits > 4) {
      throw const FormatException('currency_precision_invalid');
    }
    final sign = minor < 0 ? '-' : '';
    final value = BigInt.from(minor).abs(), scale = BigInt.from(10).pow(digits);
    final whole = (value ~/ scale).toString();
    var fraction = digits == 0
        ? ''
        : (value % scale).toString().padLeft(digits, '0');
    if (trimZeros) fraction = fraction.replaceFirst(RegExp(r'0+$'), '');
    return '$sign$whole${fraction.isEmpty ? '' : '.$fraction'}';
  }
}

/// Reject, rather than silently delete, invalid characters and extra decimals.
class FinancialInputFormatter extends TextInputFormatter {
  FinancialInputFormatter({this.decimals = 0});
  final int decimals;
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final raw = FinancialNumbers.normalize(newValue.text);
    final valid = decimals == 0
        ? RegExp(r'^\d*$')
        : RegExp('^\\d*(?:\\.\\d{0,$decimals})?\$');
    if (!valid.hasMatch(raw)) return oldValue;
    return newValue.copyWith(
      text: raw,
      selection: TextSelection.collapsed(offset: raw.length),
      composing: TextRange.empty,
    );
  }
}
