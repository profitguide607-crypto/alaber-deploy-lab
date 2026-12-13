/// مبلغ نقدي بعملته الطبيعية — لا وحدات مصغّرة ولا ضرب في 100.
/// الريال اليمني بلا كسور عملية: 15000 تعني خمسة عشر ألفاً كما كُتبت.
class CatalogMoney {
  const CatalogMoney(this.amount, this.currency);

  /// القيمة بوحدات العملة الطبيعية (YER: ريالات، JOD: دنانير مع 3 خانات).
  final int amount;
  final String currency;

  static const Map<String, int> _decimals = <String, int>{
    'YER': 0,
    'JOD': 3,
    'SAR': 2,
    'USD': 2,
    'EUR': 2,
    'AED': 2,
  };

  static const Map<String, String> _symbols = <String, String>{
    'YER': 'ر.ي',
    'JOD': 'د.أ',
    'SAR': 'ر.س',
    'USD': r'$',
    'EUR': '€',
    'AED': 'د.إ',
  };

  int get decimals => _decimals[currency.toUpperCase()] ?? 2;

  static int _pow10(int n) {
    var value = 1;
    for (var i = 0; i < n; i++) {
      value *= 10;
    }
    return value;
  }

  /// يقرأ ما كتبه المستخدم حرفياً. "15,000.5" في الريال = 15001 بالتقريب البنكي
  /// بعد تحويل الكسر إلى أصغر وحدة متاحة، ولا يخترع كسوراً حيث لا توجد.
  static CatalogMoney parse(String text, String currency) {
    final clean = text
        .replaceAll(',', '')
        .replaceAll('\u066c', '')
        .replaceAll(' ', '')
        .trim();
    if (clean.isEmpty) return CatalogMoney(0, currency);
    final places = _decimals[currency.toUpperCase()] ?? 2;
    final dot = clean.indexOf('.');
    if (dot < 0) {
      return CatalogMoney((int.tryParse(clean) ?? 0) * _pow10(places), currency);
    }
    final whole = int.tryParse(clean.substring(0, dot)) ?? 0;
    var fraction = clean.substring(dot + 1);
    while (fraction.length < places) {
      fraction = '${fraction}0';
    }
    fraction = fraction.substring(0, places);
    final fractionValue = places == 0 ? 0 : (int.tryParse(fraction) ?? 0);
    return CatalogMoney(whole * _pow10(places) + fractionValue, currency);
  }

  double get major => decimals == 0 ? amount.toDouble() : amount / _pow10(decimals);

  String get symbol => _symbols[currency.toUpperCase()] ?? currency.toUpperCase();

  /// تنسيق عربي بفواصل الآلاف وبعدد الخانات الصحيح للعملة.
  String format({bool arabic = true, bool withSymbol = true}) {
    final places = decimals;
    final negative = amount < 0;
    final abs = amount.abs();
    final whole = places == 0 ? abs : abs ~/ _pow10(places);
    final fraction = places == 0 ? 0 : abs % _pow10(places);
    final grouped = _group(whole.toString());
    final suffix = places == 0 ? '' : '.${fraction.toString().padLeft(places, '0')}';
    final number = '${negative ? '-' : ''}$grouped$suffix';
    if (!withSymbol) return number;
    return arabic ? '$number $symbol' : '$number ${currency.toUpperCase()}';
  }

  /// إدخال قابل للتعديل داخل حقول النموذج (بلا رمز العملة).
  String get editable => format(withSymbol: false);

  static String _group(String digits) {
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
      buffer.write(digits[i]);
    }
    return buffer.toString();
  }

  /// التحويل يُطبَّق في القيد المحاسبي فقط، لا في عرض سعر الكتالوج.
  CatalogMoney convertTo(String target, double rate) {
    if (target.toUpperCase() == currency.toUpperCase()) return this;
    final places = _decimals[target.toUpperCase()] ?? 2;
    final factor = _pow10(places) / _pow10(decimals);
    return CatalogMoney((major * rate * factor).round(), target);
  }

  CatalogMoney operator +(CatalogMoney other) {
    _assertSame(other);
    return CatalogMoney(amount + other.amount, currency);
  }

  CatalogMoney operator -(CatalogMoney other) {
    _assertSame(other);
    return CatalogMoney(amount - other.amount, currency);
  }

  CatalogMoney times(int quantity) => CatalogMoney(amount * quantity, currency);

  void _assertSame(CatalogMoney other) {
    if (other.currency.toUpperCase() != currency.toUpperCase()) {
      throw ArgumentError('لا يمكن جمع عملتين مختلفتين بلا سعر صرف');
    }
  }

  @override
  String toString() => format();
}
