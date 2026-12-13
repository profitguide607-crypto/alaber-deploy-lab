import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/customers/customer_registry_local.dart';

void main() {
  group('CustomerRegistry', () {
    test('يرفض الهاتف الأقصر من 9 أرقام أو الأطول من 10', () {
      expect(CustomerRegistry.isValidPhone('12345678'), isFalse);
      expect(CustomerRegistry.isValidPhone('12345678901'), isFalse);
      expect(CustomerRegistry.isValidPhone('777408477'), isTrue);
      expect(CustomerRegistry.isValidPhone('+967 777 408 477'), isTrue);
    });

    test('يمنح معرّفاً عاماً بصيغة ثابتة وفريداً', () {
      final ids = <String>{
        for (var i = 1; i <= 40; i++) CustomerRegistry.publicId(i),
      };
      expect(ids.length, greaterThan(30));
      expect(CustomerRegistry.publicId(7), startsWith('V000007-'));
    });

    test('أول شراء ينشئ عميلاً نقدياً ويحفظ المعرّف', () {
      final store = <String, Map<String, dynamic>>{};
      final registry = CustomerRegistry(
        (phone) => store[phone],
        (phone, row) => store[phone] = row,
      );
      final row = registry.register(
        name: 'أحمد',
        phone: '777408477',
        sequence: 1,
        companyId: 'cmp-alaber',
      );
      expect(row['kind'], 'cash');
      expect(row['orders_count'], 1);
      expect(row['public_id'], startsWith('V000001-'));
      expect(store['777408477']?['name'], 'أحمد');
    });

    test('رقم مكرّر في نفس الشركة يُحدَّث ولا يُنشأ عميل ثانٍ', () {
      final store = <String, Map<String, dynamic>>{};
      final registry = CustomerRegistry(
        (phone) => store[phone],
        (phone, row) => store[phone] = row,
      );
      registry.register(name: 'أ', phone: '777408477', sequence: 1, companyId: 'c1');
      final second = registry.register(
        name: 'أ', phone: '777408477', sequence: 2, companyId: 'c1',
      );
      expect(store.length, 1);
      expect(second['orders_count'], 2);
    });

    test('رقم مكرّر لشركة أخرى يُقبل بمعرّف مستقل', () {
      final store = <String, Map<String, dynamic>>{};
      final registry = CustomerRegistry(
        (phone) => store[phone],
        (phone, row) => store[phone] = row,
      );
      registry.register(name: 'أ', phone: '777408477', sequence: 1, companyId: 'c1');
      final second = registry.register(name: 'ب', phone: '777408477', sequence: 2, companyId: 'c2');
      expect(second['company_id'], 'c2');
      expect(second['id'], 'cus-c2-777408477');
    });
  });
}
