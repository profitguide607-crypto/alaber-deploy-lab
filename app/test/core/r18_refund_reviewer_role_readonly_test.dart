import 'package:app/core/authorization/access_registry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('refund reviewer is an explicit minimal owner-assigned template', () {
    final permissions = staffRoleTemplates['مراجع الاسترداد']!.toSet();
    expect(
      permissions,
      containsAll([
        'orders:write',
        'accounting:read',
        'payments:write',
        'screen:orders',
        'screen:order-management',
      ]),
    );
    expect(permissions, isNot(contains('companies:manage')));
    expect(permissions, isNot(contains('accounting:write')));
    expect(permissions, isNot(contains('inventory:write')));
    expect(permissions, isNot(contains('users:manage')));
    expect(registeredPermissions.toSet().containsAll(permissions), isTrue);
  });
  test('approval and read-only audit roles are not silently escalated', () {
    expect(staffRoleTemplates['معتمد'], isNot(contains('accounting:read')));
    expect(staffRoleTemplates['مراجع'], isNot(contains('payments:write')));
    expect(staffRoleTemplates['مراجع'], isNot(contains('orders:write')));
  });
}
