import '../../core/database/local_entity_store.dart';

/// بنك ومحافظ بأسماء مؤقتة قابلة للتغيير من شاشة البنوك والمحافظ.
/// البيانات سجلات في القاعدة، لا قيم مثبّتة في الكود.
void ensurePaymentAccounts(LocalEntityStore store, {required String companyId}) {
  final List<Map<String, dynamic>> rows = <Map<String, dynamic>>[
    <String, dynamic>{
      'id': 'bank-$companyId-1',
      'company_id': companyId,
      'kind': 'bank',
      'code': '1110',
      'name_ar': 'بنك رقم 1',
      'name_en': 'Bank 1',
      'currency': 'YER',
      'opening_balance': 0,
      'active': true,
    },
    for (int i = 1; i <= 3; i++)
      <String, dynamic>{
        'id': 'wallet-$companyId-$i',
        'company_id': companyId,
        'kind': 'wallet',
        'code': '112$i',
        'name_ar': 'محفظة رقم $i',
        'name_en': 'Wallet $i',
        'currency': 'YER',
        'opening_balance': 0,
        'active': true,
      },
  ];
  for (final Map<String, dynamic> row in rows) {
    if (store.get(row['kind'] == 'bank' ? 'bank_account' : 'wallet_account', row['id'].toString()) != null) {
      continue;
    }
    store.put(
      type: row['kind'] == 'bank' ? 'bank_account' : 'wallet_account',
      id: row['id'].toString(),
      payload: row,
    );
  }
}

/// شرط استلام قيمة الفاتورة عند التسليم (دفع عند الاستلام).
class DeliverySettlement {
  const DeliverySettlement({
    required this.invoiceTotal,
    required this.collected,
    required this.requiresCashOnDelivery,
    this.currency = 'YER',
  });

  final int invoiceTotal;
  final int collected;
  final bool requiresCashOnDelivery;
  final String currency;

  int get outstanding => (invoiceTotal - collected).clamp(0, 1 << 62);
  bool get settled => collected >= invoiceTotal;

  /// لا تسليم بلا تحصيل كامل عند الدفع عند الاستلام.
  bool get canHandover => !requiresCashOnDelivery || settled;

  String get reason => canHandover
      ? 'يمكن التسليم — المبلغ مكتمل'
      : 'لا تسليم: متبقٍ $outstanding $currency من أصل $invoiceTotal';
}
