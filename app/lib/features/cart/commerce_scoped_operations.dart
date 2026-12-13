part of 'commerce_repository.dart';

extension CommerceScopedOperations on CommerceRepository {
  bool _activeCommerceActor() {
    final user = _ref.read(sessionProvider).asData?.value;
    return user != null && user.isActive && !user.mustChangePassword;
  }

  Future<T> _commerceWork<T>(
    Future<T> Function() work, {
    bool manager = false,
  }) {
    final warehouse = _ref.read(selectedWarehouseProvider);
    bool allowed() {
      final user = _ref.read(sessionProvider).asData?.value;
      final company = _ref.read(selectedCompanyProvider);
      return _activeCommerceActor() &&
          _ref.read(selectedWarehouseProvider) == warehouse &&
          (!manager ||
              (user?.isGuest == false &&
                  company != null &&
                  user!.hasPermissionFor(company, 'orders:write')));
    }

    if (!allowed()) throw StateError('permission_denied');
    return runRepositoryWork(_ref, work, isAllowed: allowed);
  }

  Future<List<CustomerAddress>> addresses() =>
      _commerceWork(() => _addressesImpl());
  Future<CustomerAddress> addAddress({
    required String recipient,
    required String phone,
    required String countryCode,
    required String city,
    required String addressLine,
  }) => _commerceWork(
    () => _addAddressImpl(
      recipient: recipient,
      phone: phone,
      countryCode: countryCode,
      city: city,
      addressLine: addressLine,
    ),
  );
  Future<CustomerAddress> updateAddress({
    required String id,
    required String recipient,
    required String phone,
    required String countryCode,
    required String city,
    required String addressLine,
  }) => _commerceWork(
    () => _updateAddressImpl(
      id: id,
      recipient: recipient,
      phone: phone,
      countryCode: countryCode,
      city: city,
      addressLine: addressLine,
    ),
  );
  Future<void> deleteAddress(String id) =>
      _commerceWork(() => _deleteAddressImpl(id));
  Future<List<Map<String, dynamic>>> orders() =>
      _commerceWork(() => _ordersImpl());
  Future<Map<String, dynamic>> order(String id) =>
      _commerceWork(() => _orderImpl(id));
  Future<Uint8List> invoicePdf(String c, String id) {
    _requireSelectedCompany(c);
    return _commerceWork(() => _invoicePdfImpl(c, id));
  }

  Future<Uint8List> invoiceThermalFile(String c, String id) {
    _requireSelectedCompany(c);
    return _commerceWork(() => _invoiceThermalFileImpl(c, id));
  }

  void _requireSelectedCompany(String company) {
    if (company != _ref.read(selectedCompanyProvider)) {
      throw StateError("invoice_company_mismatch");
    }
  }

  Future<Map<String, dynamic>> changeOrderStatus(String id, String status) =>
      _commerceWork(() => _changeOrderStatusImpl(id, status), manager: true);
  Future<Map<String, dynamic>> changeShipmentStatus(String id, String status) =>
      _commerceWork(() => _changeShipmentStatusImpl(id, status), manager: true);
  Future<List<CustomerAddress>> _refreshAddressesImpl(String scope) =>
      _commerceWork(() => _loadAddresses(scope));
  Future<List<Map<String, dynamic>>> _refreshOrdersImpl(String scope) =>
      _commerceWork(() => _loadOrders(scope));
  Future<Map<String, dynamic>> _refreshOrderImpl(String scope, String id) =>
      _commerceWork(() => _loadOrder(scope, id));

  void _validateAddressRow(Map<String, dynamic> row, {String? expectedId}) {
    final actor = _ref.read(sessionProvider).asData?.value?.id;
    final id = row['id'];
    if (id is! String ||
        id.isEmpty ||
        (expectedId != null && id != expectedId) ||
        [
          row['user_id'],
          row['owner_account_id'],
        ].any((value) => value != null && value != actor)) {
      throw const FormatException('address_actor_or_id_mismatch');
    }
  }

  void _validateOrderRow(Map<String, dynamic> row, {String? expectedId}) {
    final actor = _ref.read(sessionProvider).asData?.value?.id;
    final company = _ref.read(selectedCompanyProvider);
    final canReadAny =
        company != null &&
        _ref
                .read(sessionProvider)
                .asData
                ?.value
                ?.hasPermissionFor(company, 'orders:read:any') ==
            true;
    final id = row['id'];
    if (id is! String ||
        id.isEmpty ||
        (expectedId != null && id != expectedId) ||
        (row['company_id'] ?? row['companyId']) != company ||
        (!canReadAny &&
            [
              row['user_id'],
              row['owner_account_id'],
            ].any((value) => value != null && value != actor))) {
      throw const FormatException('order_actor_company_or_id_mismatch');
    }
  }
}
