part of 'commerce_repository.dart';

extension CommerceLocalCheckout on CommerceRepository {
  /// إتمام الطلب محليًا بالكامل: طلب في السجل المحلي بحالة bانتظار الموافقة،
  /// بوسيلة دفع محددة، ثم تفريغ السلة. لا يحتاج شبكة ولا عنوان مسجّل.
  Future<Map<String, dynamic>> _localCheckoutImpl({
    required String companyId,
    required String warehouseId,
    required String paymentMethod,
    required String customerName,
    required String phone,
    String addressLine = '',
    String? serviceArea,
    int deliveryFeeMinor = 0,
    String? deliveryTierId,
    String? deliveryLabel,
    bool deliveryPending = false,
    String? paymentMethodId,
    String? paymentReference,
    String paymentSenderAccount = '',
    String paymentAttachment = '',
    String? paymentCurrency,
    String? reviewedLocalTaxHash,
  }) async {
    await _checkVisitor('orders:write', companyId: companyId);
    if (paymentMethod != 'cod') {
      await PaymentProofInput.verifyAttachment(paymentAttachment);
    }
    final local = await _local;
    final scope = _scope(local, companyId: companyId, warehouseId: warehouseId);
    final rows = local
        .listScoped('cart_line', scope)
        .where(
          (item) =>
              item['company_id']?.toString() == companyId &&
              item['warehouse_id']?.toString() == warehouseId,
        )
        .toList(growable: false);
    if (rows.isEmpty) throw StateError('cart_empty');
    final subtotal = cartSubtotalMinor(rows);
    if (subtotal == null) throw StateError('cart_price_missing');
    final currency = rows.first['currency']?.toString() ?? 'YER';
    if (!{'cod', 'bank', 'wallet'}.contains(paymentMethod) ||
        deliveryFeeMinor < 0) {
      throw StateError('payment_method_invalid');
    }
    if ((paymentCurrency ?? currency) != currency) {
      throw StateError('payment_currency_mismatch');
    }
    if (rows.any((r) => r['currency'] != currency)) {
      throw StateError('payment_currency_mismatch');
    }
    final category = DeliveryCategories.list(
      local,
      companyId,
      onlyActive: true,
    ).where((c) => c.id == deliveryTierId && c.currency == currency).toList();
    if (category.length != 1 ||
        deliveryPending ||
        category.single.feeMinor != deliveryFeeMinor ||
        category.single.nameAr != deliveryLabel) {
      throw StateError('delivery_category_changed_review_required');
    }
    DeliveryServiceArea.requireCompatible(
      active: category.single.active,
      currency: category.single.currency,
      orderCurrency: currency,
      policy: category.single.serviceAreaPolicy,
      areas: category.single.serviceAreas,
      selected: serviceArea,
      address: addressLine,
    );
    final taxQuote = LocalSalesTax(local).quote(
      company: companyId,
      warehouse: warehouseId,
      currency: currency,
      items: rows,
      delivery: category.single.feeMinor,
    );
    if (reviewedLocalTaxHash != taxQuote['hash']) {
      throw StateError('local_tax_quote_changed_review_required');
    }
    final total = taxQuote['total_minor'] as int;
    if (total < 0 || total > 9007199254740991) {
      throw StateError('order_amount_out_of_range');
    }
    final localOnly =
        local.get('company', companyId)?['local_only'] == true ||
        local.get('company', companyId)?['local_only'] == 1;
    final payments = _ref.read(localPaymentServiceProvider);
    final method = paymentMethod == 'cod'
        ? null
        : payments.checkoutMethod(
            local,
            company: companyId,
            methodId: paymentMethodId ?? '',
            kind: paymentMethod,
            currency: currency,
            reference: paymentReference ?? '',
            senderAccount: paymentSenderAccount,
            attachment: paymentAttachment,
          );
    if (method != null && deliveryPending) {
      throw StateError('payment_delivery_unconfirmed');
    }
    return local.database.transaction(() {
      final seen = <String>{};
      for (final line in rows) {
        final id = '${line['variant_id']}';
        if (!seen.add(id)) throw StateError('duplicate_order_product');
        LocalCheckoutProductGuard.validate(
          line: line,
          product: local.get('product', id),
          company: companyId,
          warehouse: warehouseId,
          currency: currency,
          available: StockBook(local).sellableQuantity(
            companyId: companyId,
            warehouseId: warehouseId,
            productId: id,
          ),
        );
      }
      // سجل العملاء المحلي: يمنع تكرار الهاتف، يمنح معرّفاً عاماً، ويرقّي
      // الزائر إلى عميل نقدي بعد أول عملية شراء (لا حاجة لخطوة إضافية).
      final registry = CustomerRegistry(
        (String phone) {
          for (final row in local.list('customer')) {
            if (row['company_id'] == companyId &&
                row['owner_account_id'] == _accountId(local) &&
                [row['phone'], row['email']].whereType<String>().any(
                  (v) => v.isNotEmpty && ContactIdentity.normalize(v) == phone,
                )) {
              return row;
            }
          }
          return null;
        },
        (String phone, Map<String, dynamic> row) => local.put(
          type: 'customer',
          id: row['id'].toString(),
          payload: {...row, 'address_line': addressLine.trim()},
        ),
      );
      final Map<String, dynamic> customer;
      try {
        customer = registry.register(
          name: customerName,
          phone: phone,
          sequence: local.list('customer').length + 1,
          companyId: companyId,
          ownerAccountId: _accountId(local),
        );
      } on FormatException catch (error) {
        throw StateError('customer_invalid:${error.message}');
      }
      final sequence = local.list('order').length + 1;
      final orderId =
          'local-ord-${DateTime.now().toUtc().microsecondsSinceEpoch}';
      final orderNumber = 'ORD-${sequence.toString().padLeft(4, '0')}';
      final order = <String, dynamic>{
        'id': orderId,
        'order_number': orderNumber,
        'status': 'pending_approval',
        if (localOnly) 'recognition_policy': 'on_receipt_v1',
        'payment_status': method == null ? 'unpaid' : 'awaiting_review',
        'payment_currency': paymentCurrency ?? currency,
        if (method != null) ...{
          'payment_method_id': method['id'],
          'payment_method_label': method['public_label'],
          'payment_reference': paymentReference!.trim(),
        },
        'payment_method': paymentMethod,
        'company_id': companyId,
        'warehouse_id': warehouseId,
        'owner_account_id': _accountId(local),
        'customer_name': customerName,
        'customer_id': customer['id'],
        'customer_public_id': customer['public_id'],
        'phone': customer['phone'],
        'email': customer['email'],
        'address_snapshot': {
          'recipient': customerName,
          'contact': phone,
          'address_line': addressLine.trim(),
          'service_area': serviceArea,
          'service_area_policy': category.single.serviceAreaPolicy,
        },
        'currency': currency,
        'subtotal_minor': subtotal,
        'delivery_fee_minor': deliveryFeeMinor,
        'total_minor': total,
        'local_tax_snapshot': taxQuote,
        'tax_minor': taxQuote['tax_minor'],
        'discount_minor': taxQuote['discount_minor'],
        'delivery_tier': ?deliveryTierId,
        'delivery_label': ?deliveryLabel,
        'delivery_pending': deliveryPending,
        'items': rows
            .map(
              (item) => <String, dynamic>{
                'variantId': item['variant_id']?.toString(),
                'product_name': item['product_name']?.toString(),
                'sku': item['sku']?.toString(),
                'quantity': (item['quantity'] as num?)?.toInt() ?? 1,
                'unit_price_minor':
                    (item['unit_price_minor'] as num?)?.toInt() ?? 0,
                'currency': item['currency']?.toString() ?? currency,
                'image_url': item['image_url']?.toString(),
              },
            )
            .toList(growable: false),
        'created_at': DateTime.now().toUtc().toIso8601String(),
        'local_pending': true,
        'sync_state': localOnly ? 'local_only' : 'pending_sync',
      };
      if (localOnly) {
        local.put(type: 'order', id: orderId, scope: scope, payload: order);
      } else {
        local.putAndQueue(
          type: 'order',
          id: orderId,
          scope: scope,
          payload: <String, dynamic>{...order, 'sync_action': 'checkout'},
          operationId: _scopedOperationId(scope, _op('local-checkout')),
          requestHash: 'local-checkout:$orderId',
        );
      }
      if (method != null) {
        payments.recordCheckoutProof(
          local,
          order: order,
          method: method,
          reference: paymentReference!,
        );
      }
      for (final row in rows) {
        final variantId = row['variant_id']?.toString();
        if (variantId != null) {
          local.database.deleteEntity('cart_line', _scopedId(scope, variantId));
        }
      }
      return order;
    });
  }
}
