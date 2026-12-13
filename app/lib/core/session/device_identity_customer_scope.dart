part of 'device_identity_service.dart';

abstract final class DeviceCustomerScopes {
  static bool valid(Object? value) {
    if (value is! List) return false;
    final ids = <String>{};
    for (final scope in value) {
      if (scope is! Map ||
          scope['companyId'] is! String ||
          (scope['companyId'] as String).isEmpty ||
          !ids.add(scope['companyId'] as String) ||
          scope['roles'] is! List ||
          (scope['roles'] as List).length != 1 ||
          (scope['roles'] as List).single != 'customer' ||
          scope['permissions'] is! List ||
          (scope['permissions'] as List).any(
            (p) => p is! String || !deviceCustomerPermissionCeiling.contains(p),
          )) {
        return false;
      }
    }
    return true;
  }

  /// Local registration never assigns membership in a server-authoritative shop.
  /// Existing identities are not automatically expanded when a company is added.
  static List<Map<String, dynamic>> forLocalStores(LocalEntityStore store) => [
    for (final company in store.list('company'))
      if ((company['local_only'] == true || company['local_only'] == 1) &&
          company['is_active'] != false &&
          company['is_active'] != 0)
        {
          'companyId': company['id'],
          'roles': ['customer'],
          'permissions': deviceCustomerPermissionCeiling.toList(),
        },
  ];
}
