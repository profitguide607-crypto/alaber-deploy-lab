part of 'commerce_repository.dart';

extension CommerceAddressCommands on CommerceRepository {
  Map<String, dynamic> _addressFields(
    String recipient,
    String phone,
    String countryCode,
    String city,
    String addressLine,
  ) => AddressOutboxProtocol.fields(
    recipient: recipient,
    phone: phone,
    countryCode: countryCode,
    city: city,
    addressLine: addressLine,
  );

  void _assertAddressSettled(LocalEntityStore local, String id) {
    if (local.database.addressNeedsDeliveryReview(id)) {
      throw StateError(
        'للعنوان عملية غير مؤكدة؛ انتظر المزامنة أو راجع التعارض قبل تعديله أو استخدامه',
      );
    }
  }

  void _queueAddress(
    LocalEntityStore local,
    String scope,
    String actor,
    String action,
    String id,
    Map<String, dynamic> row, {
    Map<String, dynamic>? fields,
    String? revision,
  }) {
    final command = AddressOutboxProtocol.command(
      actor: actor,
      action: action,
      id: id,
      fields: fields,
      revision: revision,
    );
    local.database.putAndQueueAtomic(
      entityType: 'address',
      entityId: _scopedId(scope, id),
      payload: {
        ...row,
        'id': id,
        'owner_account_id': actor,
        'local_pending': true,
        '_address_command': command,
      },
      operationId: AddressOutboxProtocol.newId('addr-op'),
      operation: action,
      requestHash: command['requestHash'] as String,
      deleted: action == 'delete',
      version:
          ((local.database.entityRecord(
                        'address',
                        _scopedId(scope, id),
                      )?['version']
                      as num?)
                  ?.toInt() ??
              0) +
          1,
    );
  }

  Future<CustomerAddress> _addAddressImpl({
    required String recipient,
    required String phone,
    required String countryCode,
    required String city,
    required String addressLine,
  }) async {
    final fields = _addressFields(
      recipient,
      phone,
      countryCode,
      city,
      addressLine,
    );
    final local = await _local;
    final actor = _accountId(local);
    final scope = _usesLocalCommerce
        ? _localAddressScope(local)
        : _scope(local);
    final id = AddressOutboxProtocol.newId('addr');
    final row = {
      ...fields,
      'id': id,
      'owner_account_id': actor,
      'address_line': fields['addressLine'],
      'country_code': fields['countryCode'],
      'local_pending': !_usesLocalCommerce,
    };
    if (_usesLocalCommerce) {
      local.put(
        type: 'address',
        id: id,
        scope: scope,
        payload: {...row, 'local_only': true},
      );
    } else {
      _queueAddress(local, scope, actor, 'create', id, row, fields: fields);
    }
    return CustomerAddress.fromJson(row);
  }

  Future<CustomerAddress> _updateAddressImpl({
    required String id,
    required String recipient,
    required String phone,
    required String countryCode,
    required String city,
    required String addressLine,
  }) async {
    final fields = _addressFields(
      recipient,
      phone,
      countryCode,
      city,
      addressLine,
    );
    final local = await _local;
    final localEntry = _usesLocalCommerce
        ? _localAddressEntries(local)
              .where((e) => e.payload['id'] == id)
              .firstOrNull
        : null;
    if (_usesLocalCommerce && localEntry == null) {
      throw StateError('address_not_in_current_scope');
    }
    final scope = localEntry?.scope ?? _scope(local);
    final previous =
        localEntry?.payload ?? local.getScoped('address', scope, id);
    if (previous == null) throw StateError('address_not_in_current_scope');
    _assertAddressSettled(local, id);
    final row = {
      ...previous,
      ...fields,
      'address_line': fields['addressLine'],
      'country_code': fields['countryCode'],
      'local_pending': !_usesLocalCommerce,
    };
    if (_usesLocalCommerce) {
      local.put(type: 'address', id: id, scope: scope, payload: row);
    } else {
      _queueAddress(
        local,
        scope,
        _accountId(local),
        'update',
        id,
        row,
        fields: fields,
        revision: previous['revision'] as String?,
      );
    }
    return CustomerAddress.fromJson(row);
  }

  Future<void> _deleteAddressImpl(String id) async {
    final local = await _local;
    final localEntry = _usesLocalCommerce
        ? _localAddressEntries(local)
              .where((e) => e.payload['id'] == id)
              .firstOrNull
        : null;
    if (_usesLocalCommerce && localEntry == null) {
      throw StateError('address_not_in_current_scope');
    }
    final scope = localEntry?.scope ?? _scope(local);
    final previous =
        localEntry?.payload ?? local.getScoped('address', scope, id);
    if (previous == null) throw StateError('address_not_in_current_scope');
    _assertAddressSettled(local, id);
    if (_usesLocalCommerce) {
      local.put(
        type: 'address',
        id: id,
        scope: scope,
        payload: previous,
        deleted: true,
      );
    } else {
      _queueAddress(
        local,
        scope,
        _accountId(local),
        'delete',
        id,
        previous,
        revision: previous['revision'] as String?,
      );
    }
  }
}
