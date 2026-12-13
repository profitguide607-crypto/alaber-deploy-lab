part of 'commerce_repository.dart';

extension CommerceCheckoutRemote on CommerceRepository {
  Future<Map<String, dynamic>> _checkoutImpl({
    required String addressId,
    required String companyId,
    required String warehouseId,
    required String idempotencyKey,
    String? quoteCurrency,
    String? couponCode,
    List<Map<String, dynamic>>? expectedItems,
    Map<String, dynamic>? reviewedCloudQuote,
  }) async {
    final local = await _local;
    final actor = _accountId(local);
    final scope = _scope(local, companyId: companyId, warehouseId: warehouseId);
    _assertAddressSettled(local, addressId);
    final existing = local.database.syncOperation(idempotencyKey);
    if (existing != null) {
      final old = jsonDecode(existing['payload_json'] as String) as Map;
      final command = old['_commerce_command'];
      if (command is! Map ||
          command['protocol'] != CommerceOutboxProtocol.checkout ||
          command['actorId'] != actor ||
          command['companyId'] != companyId ||
          command['warehouseId'] != warehouseId ||
          (command['request'] as Map)['addressId'] != addressId) {
        throw StateError('checkout_key_requires_review');
      }
      final wire = command['request'] as Map;
      if (wire['reviewedQuoteHash'] != reviewedCloudQuote?['quoteHash'] ||
          (reviewedCloudQuote != null &&
              jsonEncode(wire['delivery']) !=
                  jsonEncode({
                    'id': (reviewedCloudQuote['delivery'] as Map)['id'],
                    'revision':
                        (reviewedCloudQuote['delivery'] as Map)['revision'],
                  })) ||
          wire['quoteCurrency'] != quoteCurrency ||
          wire['couponCode'] != couponCode ||
          (expectedItems != null &&
              !_matchesReviewedCart(
                expectedItems,
                (wire['reviewedItems'] as List)
                    .map((r) => Map<String, dynamic>.from(r as Map))
                    .toList(),
                companyId,
                warehouseId,
              ))) {
        throw StateError('checkout_key_requires_review');
      }
      _requireSettledCommerce(local, actor, exceptOperation: idempotencyKey);
      await _dispatchCommerce(idempotencyKey);
      final matches = local
          .listScoped('order', scope)
          .where((r) => r['idempotency_key'] == idempotencyKey)
          .toList();
      if (matches.isNotEmpty) return matches.single;
      throw StateError('checkout_delivery_requires_review');
    }
    if (reviewedCloudQuote == null) {
      throw StateError('server_delivery_quote_required');
    }
    _requireSettledCommerce(local, actor);
    final revision = await _cartRevisionForMutation(local, scope, actor);
    _requireSettledCommerce(local, actor);
    final cartRows = local.listScoped('cart_line', scope);
    final items = cartRows
        .map(
          (r) => <String, dynamic>{
            'variantId': r['variant_id'],
            'quantity': r['quantity'],
          },
        )
        .toList(growable: false);
    if (items.isEmpty || items.length > 100) {
      throw StateError('راجع السلة غير الفارغة قبل إنشاء الطلب');
    }
    if (expectedItems != null &&
        !_matchesReviewedCart(expectedItems, items, companyId, warehouseId)) {
      throw StateError(
        'Cart changed after it was reviewed; refresh before checkout',
      );
    }
    final subtotal = cartSubtotalMinor(cartRows);
    final currency = cartRows.first['currency'];
    if (subtotal == null ||
        currency is! String ||
        !RegExp(r'^[A-Z]{3}$').hasMatch(currency)) {
      throw StateError('online_price_review_required');
    }
    if ((reviewedCloudQuote['actorId'] != actor ||
        reviewedCloudQuote['companyId'] != companyId ||
        reviewedCloudQuote['warehouseId'] != warehouseId ||
        reviewedCloudQuote['cartRevision'] != revision ||
        reviewedCloudQuote['currency'] != currency ||
        reviewedCloudQuote['subtotalMinor'] != subtotal ||
        !_matchesReviewedCart(
          cartRows,
          (reviewedCloudQuote['items'] as List)
              .map((r) => Map<String, dynamic>.from(r as Map))
              .toList(),
          companyId,
          warehouseId,
        ))) {
      throw StateError('checkout_quote_changed_review_required');
    }
    final cartVersions = <String, int>{
      for (final row in cartRows)
        row['variant_id'].toString():
            (local.database.entityRecord(
                      'cart_line',
                      _scopedId(scope, row['variant_id'].toString()),
                    )?['version']
                    as num?)
                ?.toInt() ??
            0,
    };
    final wire = <String, dynamic>{
      'delivery': {
        'id': (reviewedCloudQuote['delivery'] as Map)['id'],
        'revision': (reviewedCloudQuote['delivery'] as Map)['revision'],
      },
      'reviewedQuoteHash': reviewedCloudQuote['quoteHash'],
      'addressId': addressId,
      'companyId': companyId,
      'warehouseId': warehouseId,
      'recognitionPolicy': 'on_receipt_v1',
      'cartRevision': revision,
      'quoteCurrency': ?quoteCurrency,
      'couponCode': ?couponCode,
      'reviewedItems': items,
      'reviewedPrice': {
        'subtotalMinor': subtotal,
        'totalMinor': subtotal,
        'currency': currency,
      },
    };
    final command = <String, dynamic>{
      'protocol': CommerceOutboxProtocol.checkout,
      'actorId': actor,
      'companyId': companyId,
      'warehouseId': warehouseId,
      'request': wire,
      'apiDestination': _commerceApiDestination,
      'reviewedTotals': {
        'currency': reviewedCloudQuote['currency'],
        'netMinor': reviewedCloudQuote['netMinor'],
        'taxMinor': reviewedCloudQuote['taxMinor'],
        'totalMinor': reviewedCloudQuote['totalMinor'],
        'feeMinor': (reviewedCloudQuote['delivery'] as Map)['feeMinor'],
      },
    };
    final orderId = 'local-$idempotencyKey';
    final order = <String, dynamic>{
      'id': orderId,
      'order_number': orderId,
      'status': 'awaiting_price_confirmation',
      'sync_state': 'pending_sync',
      'reviewed_cloud_total_minor': reviewedCloudQuote['totalMinor'],
      'reviewed_cloud_quote_hash': reviewedCloudQuote['quoteHash'],
      'company_id': companyId,
      'warehouse_id': warehouseId,
      'owner_account_id': actor,
      'address_id': addressId,
      'idempotency_key': idempotencyKey,
      'items': items,
      'local_pending': true,
      'sync_action': 'checkout',
      'created_at': DateTime.now().toUtc().toIso8601String(),
      '_commerce_command': command,
      '_reviewed_versions': cartVersions,
    };
    local.database.putAndQueueAtomic(
      entityType: 'order',
      entityId: _scopedId(scope, orderId),
      payload: order,
      operationId: idempotencyKey,
      operation: 'upsert',
      requestHash: CommerceOutboxProtocol.fingerprint(command),
      version: 1,
    );
    await _dispatchCommerce(idempotencyKey);
    final confirmed = local
        .listScoped('order', scope)
        .where((r) => r['idempotency_key'] == idempotencyKey)
        .toList();
    final current = confirmed.isEmpty ? order : confirmed.single;
    final status = local.database.syncOperation(idempotencyKey)?['status'];
    return {
      ...current,
      if (status == 'conflict' || status == 'dead_letter')
        'sync_state': 'delivery_review_required',
    };
  }
}
