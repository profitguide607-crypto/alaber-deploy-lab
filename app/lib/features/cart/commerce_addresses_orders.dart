part of 'commerce_repository.dart';

extension CommerceAddressesOrders on CommerceRepository {
  Future<List<CustomerAddress>> _loadAddresses(String scope) async {
    final rows = _rows(
      (await _ref.read(dioProvider).get<List<dynamic>>('/addresses')).data,
    );
    for (final row in rows) {
      _validateAddressRow(row);
    }
    final local = await _local;
    if (_scope(local) != scope) {
      throw LocalWriteBlocked('commerce_scope_changed');
    }
    local.database.transaction(() {
      final serverIds = rows.map((row) => row['id'].toString()).toSet();
      for (final row in rows) {
        final id = row['id'].toString();
        if (!local.database.addressHasUnsettledOperation(
          _scopedId(scope, id),
        )) {
          local.put(type: 'address', id: id, scope: scope, payload: row);
        }
      }
      for (final row in local.listScoped('address', scope)) {
        final id = row['id'].toString();
        if (!serverIds.contains(id) &&
            !local.database.addressHasUnsettledOperation(
              _scopedId(scope, id),
            )) {
          local.database.deleteEntity('address', _scopedId(scope, id));
        }
      }
    });
    return local
        .listScoped('address', scope)
        .map(CustomerAddress.fromJson)
        .toList();
  }

  Future<List<CustomerAddress>> _addressesImpl() async {
    final local = await _local;
    if (_usesLocalCommerce) {
      return _localAddressEntries(local)
          .map((entry) => CustomerAddress.fromJson(entry.payload))
          .toList();
    }
    final scope = _scope(local);
    final cached = local.listScoped('address', scope);
    if (cached.isNotEmpty) {
      unawaited(
        _refreshAddressesImpl(scope)
            .catchError((_) => const <CustomerAddress>[]),
      );
      return cached.map(CustomerAddress.fromJson).toList();
    }
    try {
      return await _refreshAddressesImpl(scope);
    } on DioException catch (e) {
      if (!_offline(e)) rethrow;
      return const [];
    }
  }

  /// سلة الجهاز: تُقرأ كل سطور cart_line محلياً، ثم تُفضَّل سطور الشركة
  /// المختارة إن وُجدت. كان فلتر الشركة يُخفي السطر المضاف حديثاً عندما
  /// يختلف معرّف الشركة في مسار المنتج عن الشركة المختارة في الواجهة،
  /// فتظهر السلة فارغة بعد إضافة ناجحة.
  /// سلة الحساب الحالي فقط، مفلترةً بشركته المختارة.
  ///
  /// كان الفلتر يُعيد كل السطور عند عدم وجود سطر مطابق للشركة، فظهرت سطور
  /// حساب آخر (أو شركة أخرى) داخل سلة المستخدم. القاعدة الآن صريحة:
  /// نطاق الحساب شرط، والشركة المختارة شرط إن وُجدت؛ ولا تراجع عند الفراغ.
  /// عدم اختيار شركة (شاشة العرض فقط) يعني إظهار سطور الحساب كلها.
  Future<List<Map<String, dynamic>>> _ordersImpl() async {
    await _checkVisitor('orders:read', screen: 'screen:orders');
    final local = await _local;
    final scope = _scope(local);
    final cached = local.listScoped('order', scope);
    if (_usesLocalCommerce) return cached;
    if (cached.isNotEmpty) {
      unawaited(
        _refreshOrdersImpl(scope)
            .catchError((_) => const <Map<String, dynamic>>[]),
      );
      return cached;
    }
    try {
      return await _refreshOrdersImpl(scope);
    } on DioException catch (e) {
      if (!_offline(e)) rethrow;
      return const [];
    }
  }

  Future<List<Map<String, dynamic>>> _loadOrders(String scope) async {
    final rows = _rows(
      (await _ref.read(dioProvider).get<List<dynamic>>('/orders')).data,
    );
    final company = _ref.read(selectedCompanyProvider);
    final matching = rows
        .where((row) => (row['company_id'] ?? row['companyId']) == company)
        .toList();
    for (final row in matching) {
      _validateOrderRow(row);
    }
    final local = await _local;
    if (_scope(local) != scope) {
      throw LocalWriteBlocked('commerce_scope_changed');
    }
    local.database.transaction(() {
      for (final row in matching) {
        final id = row['id'].toString();
        if (!local.database.hasOutstandingSyncOperation(
          'order',
          _scopedId(scope, id),
        )) {
          local.put(
            type: 'order',
            id: id,
            scope: scope,
            payload: {...?local.getScoped('order', scope, id), ...row},
          );
        }
      }
    });
    return matching
        .map(
          (row) => local.getScoped('order', scope, row['id'].toString()) ?? row,
        )
        .toList();
  }

  Future<Map<String, dynamic>> _orderImpl(String id) async {
    await _checkVisitor('orders:read', screen: 'screen:orders');
    final local = await _local;
    final scope = _scope(local);
    final cached = local.getScoped('order', scope, id);
    if (_usesLocalCommerce) return cached ?? const {};
    if (cached != null) {
      try {
        return await _refreshOrderImpl(scope, id);
      } on DioException catch (e) {
        if (!_offline(e)) rethrow;
        return cached;
      }
    }
    try {
      return await _refreshOrderImpl(scope, id);
    } on DioException catch (e) {
      if (!_offline(e)) rethrow;
      return const {};
    }
  }

  Future<Map<String, dynamic>> _loadOrder(String scope, String id) async {
    final result =
        (await _ref
                .read(dioProvider)
                .get<Map<String, dynamic>>(
                  '/orders/${Uri.encodeComponent(id)}',
                ))
            .data ??
        const <String, dynamic>{};
    _validateOrderRow(result, expectedId: id);
    final local = await _local;
    final previous = local.getScoped('order', scope, id);
    if (local.database.hasOutstandingSyncOperation(
      'order',
      _scopedId(scope, id),
    )) {
      return previous ?? result;
    }
    final merged = {...?previous, ...result};
    local.put(type: 'order', id: id, scope: scope, payload: merged);
    return merged;
  }

  Future<Uint8List> _invoicePdfImpl(String companyId, String invoiceId) =>
      _invoiceFile(companyId, invoiceId, 'pdf');
  Future<Uint8List> _invoiceThermalFileImpl(
    String companyId,
    String invoiceId,
  ) => _invoiceFile(companyId, invoiceId, 'escpos');
  Future<Uint8List> _invoiceFile(
    String companyId,
    String invoiceId,
    String extension,
  ) async {
    final response = await _ref
        .read(dioProvider)
        .get<List<int>>(
          '/companies/${Uri.encodeComponent(companyId)}/invoices/${Uri.encodeComponent(invoiceId)}/print.$extension',
          options: Options(responseType: ResponseType.bytes),
        );
    final bytes = response.data;
    if (bytes == null || bytes.isEmpty) {
      throw const FormatException('Empty invoice file');
    }
    return Uint8List.fromList(bytes);
  }

  Future<Map<String, dynamic>> _changeOrderStatusImpl(
    String id,
    String status,
  ) => _changeOrderField(
    id,
    'status',
    status,
    '/orders/${Uri.encodeComponent(id)}/status',
  );
  Future<Map<String, dynamic>> _changeShipmentStatusImpl(
    String id,
    String status,
  ) => _changeOrderField(
    id,
    'shipment_status',
    status,
    '/orders/${Uri.encodeComponent(id)}/shipment/status',
  );
  Future<Map<String, dynamic>> _changeOrderField(
    String id,
    String field,
    String value,
    String path,
  ) async {
    final user = _ref.read(sessionProvider).asData?.value;
    if (user?.isGuest == true || (user != null && !user.isActive)) {
      throw StateError('permission_denied');
    }

    final orderStore = await _local;
    final existing = orderStore.getScoped('order', _scope(orderStore), id);
    if (existing == null ||
        (existing['company_id'] ?? existing['companyId']) !=
            _ref.read(selectedCompanyProvider)) {
      throw StateError('load_order_in_current_company_before_mutation');
    }
    if (field == 'status' &&
        value == 'delivered' &&
        existing['recognition_policy'] == 'on_receipt_v1') {
      throw StateError('customer_receipt_required');
    }
    try {
      final result =
          (await _ref
                  .read(dioProvider)
                  .patch<Map<String, dynamic>>(path, data: {'status': value}))
              .data ??
          <String, dynamic>{};
      final local = await _local;
      final scope = _scope(local);
      final current = local.getScoped('order', scope, id) ?? {'id': id};
      if (field == 'shipment_status') {
        if (result['order_id'] != null && result['order_id'] != id) {
          throw const FormatException('shipment_order_mismatch');
        }
        local.put(
          type: 'order',
          id: id,
          scope: scope,
          payload: {
            ...current,
            'id': id,
            'shipment': result,
            'shipment_status': result['status'] ?? value,
          },
        );
      } else {
        if (result['id'] != null && result['id'] != id) {
          throw const FormatException('order_id_mismatch');
        }
        local.put(
          type: 'order',
          id: id,
          scope: scope,
          payload: {...current, ...result, 'id': id},
        );
      }
      return result;
    } on DioException catch (e) {
      if (!_offline(e)) rethrow;
      final local = await _local;
      final scope = _scope(local);
      final current = local.getScoped('order', scope, id) ?? {'id': id};
      if (current[field] == value &&
          local.database.hasOutstandingSyncOperation(
            'order',
            _scopedId(scope, id),
          )) {
        return current;
      }
      final result = {...current, field: value, 'local_pending': true};
      final operationId = _op('order-status');
      local.putAndQueue(
        type: 'order',
        id: id,
        scope: scope,
        payload: {
          ...result,
          'sync_action': field == 'status' ? 'order_status' : 'shipment_status',
          'orderId': id,
          'companyId': current['company_id'] ?? current['companyId'],
          if (field == 'shipment_status') 'shipment_status': value,
        },
        operationId: _scopedOperationId(scope, operationId),
        requestHash: 'order:$scope:$id:$field:$value',
        operation: 'update',
      );
      return result;
    }
  }
}
