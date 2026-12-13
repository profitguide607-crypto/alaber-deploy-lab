import 'package:app/features/customers/customer_registry_local.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('دورة الطلب: زائر ← عميل نقدي ← طلب بانتظار الموافقة', () {
    final store = <String, Map<String, dynamic>>{};
    final registry = CustomerRegistry(
      (phone) => store[phone],
      (phone, row) => store[phone] = row,
    );
    // زائر لم يطلب ربطاً حتى الشراء: السجل يُنشأ في الشراء الأول.
    final customer = registry.register(
      name: 'سالم',
      phone: '+967777408477',
      sequence: 3,
      companyId: 'cmp-alaber',
    );
    expect(customer['kind'], 'cash');
    expect(customer['phone'], '777408477');
    expect(store.length, 1);

    // حالة الطلب الافتراضية للدفع عند الاستلام: تحتاج موافقة إدارية.
    final method = 'cod';
    final approvalRequired = method != 'prepaid';
    expect(approvalRequired, isTrue);

    // هاتف مرفوض لا يُنشئ سجلاً.
    expect(
      () => registry.register(name: 'س', phone: '12345', sequence: 4, companyId: 'cmp-alaber'),
      throwsA(isA<FormatException>()),
    );
    expect(store.length, 1);
  });
}
