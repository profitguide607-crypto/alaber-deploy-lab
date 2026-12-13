import 'catalog_engine_models.dart';

/// تسعير الكتالوج: سعر البيع ≠ سعر التكلفة. كل حساب هنا قابل للاختبار،
/// ولا يغيّر السعر المخزَّن — يعيد نتيجة عرض مؤقتة فقط.
class CatalogPricing {
  const CatalogPricing({
    required this.cost,
    required this.listPrice,
    this.discountBp = 0,
    this.taxBp = 0,
  });

  final CatalogMoney2 cost;
  final CatalogMoney2 listPrice;
  final int discountBp;
  final int taxBp;

  CatalogMoney2 get discountAmount =>
      CatalogMoney2((listPrice.amount * discountBp) ~/ 10000, listPrice.currency);

  /// السعر النهائي للعميل بعد الخصم.
  CatalogMoney2 get effective => listPrice - discountAmount;

  /// هامش الربح الإجمالي بالسنت (amount) والنسبة.
  CatalogMoney2 get marginAmount => effective - cost;

  int get marginBp {
    if (effective.amount == 0) return 0;
    return ((marginAmount.amount * 10000) ~/ effective.amount);
  }

  /// السعر شامل الضريبة المتوقعة.
  CatalogMoney2 get withTax =>
      CatalogMoney2(effective.amount + (effective.amount * taxBp ~/ 10000), effective.currency);

  bool get sellsAtLoss => marginAmount.amount < 0;

  String get marginLabel {
    final double pct = marginBp / 100;
    return '${pct.toStringAsFixed(1)}%';
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'cost': cost.toJson(),
        'list': listPrice.toJson(),
        'discountBp': discountBp,
        'effective': effective.toJson(),
        'marginAmount': marginAmount.toJson(),
        'marginBp': marginBp,
      };
}

CatalogPricing pricingFor(CatalogEngineDraft draft) => CatalogPricing(
      cost: draft.cost,
      listPrice: draft.list,
      discountBp: draft.discountBp,
    );

/// سعر الصف في المتجر: سعر البيع الصافي بلا أي مقابل عملة.
CatalogMoney2 storePrice(CatalogEngineDraft draft) => pricingFor(draft).effective;
