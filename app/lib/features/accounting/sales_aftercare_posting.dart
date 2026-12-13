part of 'local_sales_accounting.dart';

/// Local after-sales posting on the existing invoice, stock book and journal.
/// Custody is a receivable reclassification, NEVER evidence of cash received.
extension SalesAftercarePosting on LocalSalesAccounting {
  Map<String, dynamic> assumeCodCustody({
    required String company,
    required String orderId,
    required String guarantorRole,
    required String actor,
    DateTime? at,
    bool managementOverride = false,
    String reason = '',
  }) {
    final id = '$company:$orderId';
    final previous = store.get('cod_custody', id);
    if (previous != null) {
      if (previous['guarantor_role'] != guarantorRole) {
        throw StateError('idempotency_conflict');
      }
      return previous;
    }
    final found = OrderRouting.resolve(store, company, orderId);
    final order = found.row;
    final bill = invoice(company, orderId);
    if (order['payment_method'] != 'cod' ||
        order['status'] != 'delivered' ||
        bill == null ||
        bill['status'] == 'void' ||
        bill['invoice_hold'] == true) {
      throw StateError('cod_custody_not_eligible');
    }
    if (guarantorRole != order[OrderRouting.driverKey] &&
        guarantorRole != order[OrderRouting.collectorKey]) {
      throw StateError('assigned_guarantor_required');
    }
    final history = (order['approval_history'] as List? ?? [])
        .whereType<Map>()
        .where((h) => h['to'] == 'delivered')
        .toList();
    final deliveredAt = DateTime.tryParse(
      '${order['delivered_at'] ?? (history.isEmpty ? '' : history.last['at'])}',
    );
    if (deliveredAt == null) throw StateError('delivery_confirmation_required');
    final hours = store.get('company', company)?['cod_delay_hours'] ?? 24;
    if (hours is! int || hours < 0 || hours > 720) {
      throw StateError('cod_policy_invalid');
    }
    final now = (at ?? DateTime.now()).toUtc();
    final due = deliveredAt.toUtc().add(Duration(hours: hours));
    if (now.isBefore(due) &&
        (!managementOverride || reason.trim().length < 10)) {
      throw StateError('cod_custody_not_due');
    }
    final amount = number(bill['balance_minor']);
    if (amount <= 0) throw StateError('cod_custody_not_eligible');
    final accountRow = _aftercareAsset(
      company,
      guarantorRole,
      '${bill['currency']}',
    );
    final code = '${accountRow['code']}';
    final entry = JournalEntry(
      id: 'custody:$id',
      companyId: company,
      currency: '${bill['currency']}',
      memo: 'إثبات عهدة تحصيل ${bill['invoice_number']}',
      bookedAt: now,
      lines: [
        JournalLine(account: code, debit: amount),
        JournalLine(
          account: account(company, ChartRole.receivableGeneral),
          credit: amount,
        ),
      ],
    );
    final row = {
      'id': id,
      'company_id': company,
      'order_id': orderId,
      'guarantor_role': guarantorRole,
      'account_code': code,
      'amount_minor': amount,
      'currency': bill['currency'],
      'due_at': due.toIso8601String(),
      'actor_id': actor,
      'created_at': now.toIso8601String(),
      'override': managementOverride,
      'reason': reason.trim(),
    };
    store.database.transaction(() {
      post(entry, customer: bill['customer_id']?.toString());
      store.put(type: 'cod_custody', id: id, payload: row);
      store.put(
        type: 'local_sales_invoice',
        id: id,
        payload: {
          ...bill,
          'custody_outstanding_minor': amount,
          'custody_account_code': code,
          'custody_guarantor_role': guarantorRole,
          'custody_at': now.toIso8601String(),
        },
      );
      store.put(
        type: 'audit_event',
        id: 'custody:$id',
        payload: {...row, 'action': 'cod_custody'},
      );
    });
    return row;
  }

  Map<String, dynamic> requestSalesReturn({
    required String company,
    required String orderId,
    required String operationId,
    required Map<String, int> quantities,
    required String reason,
    required String actor,
    bool refundDelivery = false,
  }) {
    if (operationId.isEmpty ||
        reason.trim().length < 5 ||
        quantities.isEmpty ||
        quantities.length > 100 ||
        quantities.values.any((q) => q <= 0 || q > 100000)) {
      throw StateError('sales_return_input_invalid');
    }
    final id = '$company:$operationId';
    final old = store.get('sales_return', id);
    final canonical = quantities.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    final signature = canonical.map((q) => '${q.key}:${q.value}').join('|');
    if (old != null) {
      if (old['order_id'] != orderId ||
          old['signature'] != signature ||
          old['reason'] != reason.trim() ||
          old['refund_delivery'] != refundDelivery) {
        throw StateError('idempotency_conflict');
      }
      return old;
    }
    final bill = invoice(company, orderId);
    final order = OrderRouting.resolve(store, company, orderId).row;
    if (bill != null && awaitsReceipt(bill)) {
      throw StateError('receipt_required_before_return');
    }
    if (bill == null ||
        bill['status'] == 'void' ||
        bill['invoice_hold'] == true ||
        !{'shipped', 'delivered'}.contains(order['status'])) {
      throw StateError('sales_return_not_eligible');
    }
    final taxSnapshot = LocalSalesTax.snapshot(bill);
    if (number(bill['tax_minor'] ?? 0) > 0 && taxSnapshot == null) {
      throw StateError('tax_snapshot_required');
    }
    // Serialize reservations: a rejected pending return must not shift the
    // rounding allocation of another outstanding partial return.
    if (store
        .list('sales_return')
        .any(
          (r) =>
              r['company_id'] == company &&
              r['order_id'] == orderId &&
              r['status'] == 'awaiting_warehouse',
        )) {
      throw StateError('sales_return_pending_review');
    }
    final used = <String, int>{};
    for (final row
        in store
            .list('sales_return')
            .where(
              (r) =>
                  r['company_id'] == company &&
                  r['order_id'] == orderId &&
                  r['status'] != 'rejected',
            )) {
      for (final item in (row['lines'] as List).whereType<Map>()) {
        final key = '${item['product_id']}';
        used[key] = (used[key] ?? 0) + number(item['quantity']);
      }
    }
    final source = (bill['items'] as List).whereType<Map>().toList();
    final lines = <Map<String, dynamic>>[];
    int amount = 0, taxAmount = 0;
    for (final item in canonical) {
      final matches = source
          .where((l) => '${l['variantId'] ?? l['variant_id']}' == item.key)
          .toList();
      if (matches.length != 1 ||
          item.value + (used[item.key] ?? 0) >
              number(matches.single['quantity'])) {
        throw StateError('sales_return_exceeds_invoiced');
      }
      final shipment = store.get(
        StockBook.type,
        'sale:$company:$orderId:${item.key}',
      );
      if (shipment == null ||
          shipment['company_id'] != company ||
          shipment['warehouse_id'] != bill['warehouse_id'] ||
          shipment['currency'] != bill['currency'] ||
          number(shipment['quantity']) != number(matches.single['quantity'])) {
        throw StateError('sale_stock_movement_required');
      }
      final price = number(matches.single['unit_price_minor']);
      final cost = number(shipment['unit_cost']);
      if (price < 0 || cost < 0) {
        throw StateError('sales_return_amount_invalid');
      }
      final savedLines = (taxSnapshot?['lines'] as List? ?? [])
          .whereType<Map>()
          .where((l) => l['product_id'] == item.key)
          .toList();
      final saved = savedLines.isEmpty ? null : savedLines.single;
      final before = used[item.key] ?? 0,
          totalQuantity = number(matches.single['quantity']);
      final net = saved == null
          ? item.value * price
          : LocalSalesTax.share(
              number(saved['net_minor']),
              before,
              item.value,
              totalQuantity,
            );
      final lineTax = saved == null
          ? 0
          : LocalSalesTax.share(
              number(saved['tax_minor']),
              before,
              item.value,
              totalQuantity,
            );
      final value = net + lineTax;
      amount += net;
      taxAmount += lineTax;
      if (amount > 9007199254740991) {
        throw StateError('sales_return_amount_invalid');
      }
      lines.add({
        'product_id': item.key,
        'quantity': item.value,
        'unit_price_minor': price,
        'unit_cost_minor': cost,
        'cost_minor': LocalSalesTax.share(
          number(
            shipment['total_cost_minor'] ?? number(shipment['quantity']) * cost,
          ),
          before,
          item.value,
          totalQuantity,
        ),
        'amount_minor': value,
        'net_minor': net,
        'tax_minor': lineTax,
        'discount_minor': saved == null
            ? 0
            : LocalSalesTax.share(
                number(saved['discount_minor']),
                before,
                item.value,
                totalQuantity,
              ),
      });
    }
    if (refundDelivery) {
      final allReturned = source.every((l) {
        final key = '${l['variantId'] ?? l['variant_id']}';
        return (used[key] ?? 0) + (quantities[key] ?? 0) ==
            number(l['quantity']);
      });
      if (!allReturned ||
          store
              .list('sales_return')
              .any(
                (r) =>
                    r['company_id'] == company &&
                    r['order_id'] == orderId &&
                    r['status'] != 'rejected' &&
                    r['refund_delivery'] == true,
              )) {
        throw StateError('delivery_refund_requires_full_return');
      }
    }
    final shipping = refundDelivery
        ? number(
            taxSnapshot?['net_delivery_minor'] ??
                bill['delivery_fee_minor'] ??
                0,
          )
        : 0;
    if (refundDelivery) {
      taxAmount += number(taxSnapshot?['delivery_tax_minor'] ?? 0);
    }
    final row = {
      'id': operationId,
      'company_id': company,
      'order_id': orderId,
      'warehouse_id': bill['warehouse_id'],
      'currency': bill['currency'],
      'signature': signature,
      'lines': lines,
      'reason': reason.trim(),
      'refund_delivery': refundDelivery,
      'subtotal_minor': amount,
      'delivery_minor': shipping,
      'amount_minor': amount + shipping + taxAmount,
      'tax_minor': taxAmount,
      'tax_account_id': taxSnapshot?['tax_account_id'],
      'tax_account_code': taxSnapshot?['tax_account_code'],
      'status': 'awaiting_warehouse',
      'requested_by': actor,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    };
    store.put(type: 'sales_return', id: id, payload: row);
    return row;
  }

  Map<String, dynamic> receiveSalesReturn({
    required String company,
    required String returnId,
    required String warehouseId,
    required String actor,
  }) {
    final id = '$company:$returnId';
    final row = store.get('sales_return', id);
    if (row == null ||
        row['company_id'] != company ||
        row['warehouse_id'] != warehouseId) {
      throw StateError('sales_return_warehouse_invalid');
    }
    if (row['status'] == 'posted') return row;
    if (row['status'] != 'awaiting_warehouse') {
      throw StateError('sales_return_not_pending');
    }
    SalesReturnInspection.requireSaleable(row);
    final orderId = '${row['order_id']}';
    final bill = invoice(company, orderId)!;
    if (bill['invoice_hold'] == true || bill['status'] == 'void') {
      throw StateError('invoice_on_hold_or_void');
    }
    if (row['refund_delivery'] == true &&
        store
            .list('sales_return')
            .any(
              (r) =>
                  r['company_id'] == company &&
                  r['order_id'] == orderId &&
                  r['id'] != row['id'] &&
                  r['status'] == 'awaiting_warehouse',
            )) {
      throw StateError('sales_return_receipt_order_required');
    }
    final amount = number(row['amount_minor']);
    final due = number(bill['balance_minor']);
    final relief = amount < due ? amount : due;
    final custody = number(bill['custody_outstanding_minor'] ?? 0);
    final custodyRelief = relief < custody ? relief : custody;
    final credit = amount - relief;
    final now = DateTime.now().toUtc();
    if (number(row['tax_minor'] ?? 0) > 0) {
      final ledger = LocalSalesTaxPolicy(
        store,
        company,
      ).account('${row['tax_account_id']}');
      if (ledger['code'] != row['tax_account_code']) {
        throw StateError('tax_return_account_changed');
      }
    }
    final entry = JournalEntry(
      id: 'return:$id',
      companyId: company,
      currency: '${bill['currency']}',
      memo: 'مردود فاتورة ${bill['invoice_number']}: ${row['reason']}',
      bookedAt: now,
      lines: [
        if (number(row['subtotal_minor']) > 0)
          JournalLine(
            account: account(company, ChartRole.salesReturns),
            debit: number(row['subtotal_minor']),
          ),
        if (number(row['delivery_minor']) > 0)
          JournalLine(
            account: account(company, ChartRole.revenueShipping),
            debit: number(row['delivery_minor']),
          ),
        if (number(row['tax_minor'] ?? 0) > 0)
          JournalLine(
            account: '${row['tax_account_code']}',
            debit: number(row['tax_minor']),
          ),
        if (custodyRelief > 0)
          JournalLine(
            account: '${bill['custody_account_code']}',
            credit: custodyRelief,
          ),
        if (relief > custodyRelief)
          JournalLine(
            account: account(company, ChartRole.receivableGeneral),
            credit: relief - custodyRelief,
          ),
        if (credit > 0)
          JournalLine(
            account: account(company, ChartRole.customerCredits),
            credit: credit,
          ),
      ],
    );
    final posted = {
      ...row,
      'status': 'posted',
      'received_by': actor,
      'received_at': now.toIso8601String(),
      'customer_credit_minor': credit,
    };
    store.database.transaction(() {
      post(entry, customer: bill['customer_id']?.toString());
      for (final line in (row['lines'] as List).whereType<Map>()) {
        final move = StockMove(
          id: 'return:$id:${line['product_id']}',
          companyId: company,
          warehouseId: warehouseId,
          productId: '${line['product_id']}',
          kind: StockMoveKind.returnIn,
          quantity: number(line['quantity']),
          unitCost: number(line['unit_cost_minor']),
          totalCostMinor: line['cost_minor'] == null
              ? null
              : number(line['cost_minor']),
          currency: '${bill['currency']}',
          at: now,
        );
        final inventoryEntry = move.toEntry(
          inventory: account(company, ChartRole.inventoryMain),
          cogs: account(company, ChartRole.cogs),
        );
        post(inventoryEntry);
        store.put(type: StockBook.type, id: move.id, payload: move.toJson());
      }
      store.put(type: 'sales_return', id: id, payload: posted);
      final balance = due - relief;
      store.put(
        type: 'local_sales_invoice',
        id: '$company:$orderId',
        payload: {
          ...bill,
          'returned_minor': number(bill['returned_minor'] ?? 0) + amount,
          'balance_minor': balance,
          'custody_outstanding_minor': custody - custodyRelief,
          'customer_credit_minor':
              number(bill['customer_credit_minor'] ?? 0) + credit,
          'payment_status': balance == 0 ? 'paid' : 'partially_paid',
        },
      );
      _aftercareOrderBalance(company, orderId, balance, 'sales_return');
      store.put(
        type: 'audit_event',
        id: 'return:$id',
        payload: {
          ...posted,
          'actor_id': actor,
          'action': 'sales_return_received',
        },
      );
    });
    return posted;
  }

  void _aftercareOrderBalance(
    String company,
    String id,
    int balance,
    String action,
  ) {
    final found = OrderRouting.resolve(store, company, id);
    store.put(
      type: 'order',
      id: found.entityId,
      payload: {
        ...found.row,
        'balance_minor': balance,
        'payment_status': balance == 0 ? 'paid' : 'partially_paid',
        'local_aftercare_action': action,
      },
    );
  }
}
