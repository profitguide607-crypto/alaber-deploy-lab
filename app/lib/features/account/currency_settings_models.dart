const maxSafeCurrencyInteger = 9007199254740991;

class SupportedCurrency {
  const SupportedCurrency(
    this.code,
    this.nameAr,
    this.nameEn, {
    this.minorUnit = 2,
  });
  final String code;
  final String nameAr;
  final String nameEn;
  final int minorUnit;
}

const supportedCurrencies = <SupportedCurrency>[
  SupportedCurrency('YER', 'ريال يمني', 'Yemeni Riyal', minorUnit: 0),
  SupportedCurrency('SAR', 'ريال سعودي', 'Saudi Riyal'),
  SupportedCurrency('USD', 'دولار أمريكي', 'US Dollar'),
  SupportedCurrency('AED', 'درهم إماراتي', 'UAE Dirham'),
  SupportedCurrency('EUR', 'يورو', 'Euro'),
];

SupportedCurrency? supportedCurrency(String code) {
  final normalized = code.trim().toUpperCase();
  for (final currency in supportedCurrencies) {
    if (currency.code == normalized) return currency;
  }
  return null;
}

class CurrencyRateValue {
  const CurrencyRateValue({required this.numerator, required this.denominator});
  final int numerator;
  final int denominator;

  factory CurrencyRateValue.fromDecimal(String input) {
    final value = input.trim();
    if (!RegExp(r'^\d+(?:\.\d{1,6})?$').hasMatch(value)) {
      throw const FormatException('أدخل رقمًا موجبًا لا يتجاوز 6 منازل عشرية');
    }
    final parts = value.split('.');
    final fraction = parts.length == 2 ? parts[1] : '';
    final scale = BigInt.from(10).pow(fraction.length);
    final digits = BigInt.parse('${parts[0]}$fraction');
    if (digits <= BigInt.zero) {
      throw const FormatException('المعدل يجب أن يكون أكبر من صفر');
    }
    final divisor = scale == BigInt.zero ? BigInt.one : scale;
    final gcd = _gcd(digits, divisor);
    final numerator = digits ~/ gcd;
    final denominator = divisor ~/ gcd;
    _assertSafe(numerator);
    _assertSafe(denominator);
    return CurrencyRateValue(
      numerator: numerator.toInt(),
      denominator: denominator.toInt(),
    );
  }

  factory CurrencyRateValue.fromIntegers(
    Object? numerator,
    Object? denominator,
  ) {
    final n = _safePositiveInteger(numerator);
    final d = _safePositiveInteger(denominator);
    final gcd = _gcd(BigInt.from(n), BigInt.from(d));
    return CurrencyRateValue(
      numerator: (BigInt.from(n) ~/ gcd).toInt(),
      denominator: (BigInt.from(d) ~/ gcd).toInt(),
    );
  }

  /// Exact six-decimal rate units; money parsers intentionally cap at four.
  int get micro {
    final scaled = BigInt.from(numerator) * BigInt.from(1000000);
    final divisor = BigInt.from(denominator);
    if (divisor <= BigInt.zero ||
        scaled <= BigInt.zero ||
        scaled % divisor != BigInt.zero) {
      throw const FormatException('rate_micro_precision_invalid');
    }
    final value = scaled ~/ divisor;
    _assertSafe(value);
    return value.toInt();
  }

  String get display {
    final scale = BigInt.from(1000000);
    final scaled =
        (BigInt.from(numerator) * scale +
            BigInt.from(denominator) ~/ BigInt.from(2)) ~/
        BigInt.from(denominator);
    final whole = scaled ~/ scale;
    var fraction = (scaled % scale).toString().padLeft(6, '0');
    fraction = fraction.replaceFirst(RegExp(r'0+$'), '');
    return fraction.isEmpty ? '$whole' : '$whole.$fraction';
  }

  Map<String, dynamic> toJson() => {
    'numerator': numerator,
    'denominator': denominator,
  };

  static BigInt _gcd(BigInt a, BigInt b) {
    var left = a.abs();
    var right = b.abs();
    while (right != BigInt.zero) {
      final remainder = left % right;
      left = right;
      right = remainder;
    }
    return left;
  }

  static void _assertSafe(BigInt value) {
    if (value <= BigInt.zero || value > BigInt.from(maxSafeCurrencyInteger)) {
      throw const FormatException('القيمة خارج النطاق الآمن');
    }
  }

  static int _safePositiveInteger(Object? raw) {
    final parsed = raw is int ? BigInt.from(raw) : BigInt.tryParse('$raw');
    if (parsed == null) throw const FormatException('معدل غير صالح');
    _assertSafe(parsed);
    return parsed.toInt();
  }
}

class ExchangeRate {
  const ExchangeRate({
    required this.companyId,
    required this.currency,
    required this.rate,
    required this.validFrom,
    this.pending = false,
  });
  final String companyId;
  final String currency;
  final CurrencyRateValue rate;
  final DateTime validFrom;
  final bool pending;

  Map<String, dynamic> toJson() => {
    'company_id': companyId,
    'currency': currency,
    ...rate.toJson(),
    'validFrom': validFrom.toUtc().toIso8601String(),
    'local_pending': pending,
  };
}

class CurrencySettingsSnapshot {
  const CurrencySettingsSnapshot({
    required this.companyId,
    required this.functionalCurrency,
    required this.rates,
    required this.fromLocal,
    this.source = 'local',
    this.excludedRateScopes = 0,
    this.updatedAt,
    this.status = 'unavailable',
  });
  final String companyId;
  final String? functionalCurrency;
  final List<ExchangeRate> rates;
  final bool fromLocal;

  /// `api` means the last successful refresh was from the server; `local`
  /// means this is a local projection (including an offline-only company).
  final String source;

  /// Historical rows kept intact but excluded from this base-currency projection.
  final int excludedRateScopes;
  final DateTime? updatedAt;

  /// `current`, `offline`, `sync_disabled`, `local_only`, or `unavailable`.
  final String status;

  /// Exact payment quotation only. This does not record a payment or settle a
  /// ledger. The checkout review flow must persist and verify this snapshot.
  Map<String, dynamic> quotePayment({
    required String from,
    required String to,
    required int amountMinor,
    required Map<String, int> precisions,
    required DateTime asOf,
  }) {
    if (amountMinor < 0 || amountMinor > maxSafeCurrencyInteger) {
      throw StateError('payment_amount_invalid');
    }
    final fromDigits = precisions[from], toDigits = precisions[to];
    if (fromDigits == null ||
        toDigits == null ||
        fromDigits < 0 ||
        fromDigits > 4 ||
        toDigits < 0 ||
        toDigits > 4) {
      throw StateError('currency_precision_required');
    }
    if (from != to && functionalCurrency == null) {
      throw StateError('functional_currency_required');
    }
    final at = asOf.toUtc();
    final one = const CurrencyRateValue(numerator: 1, denominator: 1);
    ExchangeRate? effective(String code) {
      if (code == functionalCurrency) return null;
      final available =
          rates
              .where(
                (r) =>
                    r.companyId == companyId &&
                    r.currency == code &&
                    !r.pending &&
                    !r.validFrom.isAfter(at),
              )
              .toList()
            ..sort((a, b) => b.validFrom.compareTo(a.validFrom));
      if (available.isEmpty) {
        throw StateError('approved_exchange_rate_required');
      }
      return available.first;
    }

    final source = from == to ? null : effective(from);
    final target = from == to ? null : effective(to);
    final s = source?.rate ?? one, t = target?.rate ?? one;
    final n =
        BigInt.from(s.numerator) *
        BigInt.from(t.denominator) *
        BigInt.from(10).pow(toDigits);
    final d =
        BigInt.from(s.denominator) *
        BigInt.from(t.numerator) *
        BigInt.from(10).pow(fromDigits);
    final factor = from == to
        ? one
        : CurrencyRateValue.fromIntegers(
            (n ~/ n.gcd(d)).toString(),
            (d ~/ n.gcd(d)).toString(),
          );
    final denominator = BigInt.from(factor.denominator);
    final converted =
        (BigInt.from(amountMinor) * BigInt.from(factor.numerator) +
            denominator ~/ BigInt.two) ~/
        denominator;
    if (converted > BigInt.from(maxSafeCurrencyInteger)) {
      throw StateError('payment_amount_out_of_range');
    }
    return {
      'company_id': companyId,
      'from_currency': from,
      'to_currency': to,
      'from_amount_minor': amountMinor,
      'to_amount_minor': converted.toInt(),
      'numerator': factor.numerator,
      'denominator': factor.denominator,
      'source_rate': source?.toJson(),
      'target_rate': target?.toJson(),
      'as_of': at.toIso8601String(),
      'rounding': 'nearest_minor_unit_half_up',
      'settled': false,
    };
  }

  bool get hasLocalData => functionalCurrency != null || rates.isNotEmpty;
  ExchangeRate? latestRate(String currency) {
    final matches = rates.where((rate) => rate.currency == currency).toList()
      ..sort((a, b) => b.validFrom.compareTo(a.validFrom));
    return matches.isEmpty ? null : matches.first;
  }
}
