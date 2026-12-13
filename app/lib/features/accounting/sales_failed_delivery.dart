part of 'local_sales_accounting.dart';

/// Failure is not receipt/recognition. A warehouse-confirmed return releases transit only.
extension LocalFailedDelivery on LocalSalesAccounting {
  Map<String, dynamic> markDeliveryFailed({
    required String company,
    required String orderId,
    required String reason,
    required String actor,
  }) {
    if (reason.trim().length < 10 || reason.length > 1000) {
      throw StateError('failure_reason_required');
    }
    final found = OrderRouting.resolve(store, company, orderId);
    final bill = invoice(company, orderId);
    if (bill == null ||
        !awaitsReceipt(bill) ||
        found.row['status'] != 'shipped' ||
        bill['invoice_hold'] == true) {
      throw StateError('failed_delivery_not_eligible');
    }
    if (found.row['shipment_status'] == 'delivery_failed') return found.row;
    final updated = {
      ...found.row,
      'shipment_status': 'delivery_failed',
      'failure_reason': reason.trim(),
    };
    store.database.transaction(() {
      store.put(type: 'order', id: found.entityId, payload: updated);
      store.put(
        type: 'audit_event',
        id: 'failure-mark:$company:$orderId',
        payload: {
          'company_id': company,
          'order_id': orderId,
          'actor_id': actor,
          'action': 'delivery_failed',
          'reason': reason.trim(),
          'created_at': DateTime.now().toUtc().toIso8601String(),
        },
      );
    });
    return updated;
  }

  Map<String, dynamic> closeFailedDelivery({
    required String company,
    required String orderId,
    required String operationId,
    required String reason,
    required bool stockReturned,
    required int expectedPaid,
    required String actor,
  }) {
    if (operationId.length < 16 ||
        stockReturned != true ||
        reason.trim().length < 10 ||
        reason.length > 1000) {
      throw StateError('failure_return_evidence_required');
    }
    return store.database.transaction(() {
      final old = store.get('failed_delivery_closure', '$company:$orderId');
      if (old != null) {
        if (old['operation_id'] != operationId ||
            old['reason'] != reason.trim() ||
            old['paid_minor'] != expectedPaid) {
          throw StateError('idempotency_conflict');
        }
        return old;
      }
      final found = OrderRouting.resolve(store, company, orderId);
      final order = found.row;
      final bill = invoice(company, orderId);
      if (bill == null ||
          !awaitsReceipt(bill) ||
          order['status'] != 'shipped' ||
          order['shipment_status'] != 'delivery_failed' ||
          bill['invoice_hold'] == true ||
          order['invoice_hold'] == true ||
          bill['status'] == 'void') {
        throw StateError('failed_delivery_not_eligible');
      }
      if (store.get('customer_receipt', '$company:$orderId') != null ||
          store
              .list('sales_return')
              .any(
                (r) => r['company_id'] == company && r['order_id'] == orderId,
              ) ||
          store
              .list('payment_proof')
              .any(
                (r) =>
                    r['company_id'] == company &&
                    r['invoice_id'] == orderId &&
                    r['status'] == 'pending',
              )) {
        throw StateError('aftercare_pending_evidence');
      }
      final paid = number(bill['paid_minor']);
      if (paid != expectedPaid || paid < 0 || paid > 9007199254740991) {
        throw StateError('failure_paid_changed');
      }
      final source = (bill['items'] as List).whereType<Map>().toList();
      final moves = StockBook(store)
          .moves(companyId: company)
          .where((m) => m.id.startsWith('sale:$company:$orderId:'))
          .toList();
      if (moves.length != source.length ||
          moves.any(
            (m) =>
                m.warehouseId != bill['warehouse_id'] ||
                m.currency != bill['currency'],
          )) {
        throw StateError('shipment_stock_missing');
      }
      final at = DateTime.now().toUtc();
      for (final move in moves) {
        final matching = source
            .where(
              (l) => '${l['variantId'] ?? l['variant_id']}' == move.productId,
            )
            .toList();
        if (matching.length != 1 ||
            number(matching.single['quantity']) != move.quantity) {
          throw StateError('shipment_stock_missing');
        }
        final original = store.get(StockBook.journalType, 'stock:${move.id}');
        final cost = move.totalCost;
        if (cost < 0 || cost > 9007199254740991) {
          throw StateError('stock_cost_invalid');
        }
        if (cost > 0) {
          if (original == null || (original['lines'] as List).length != 2) {
            throw StateError('transit_journal_required');
          }
          final lines = (original['lines'] as List).cast<Map>();
          final transit = account(company, ChartRole.inventoryTransit),
              inventory = account(company, ChartRole.inventoryMain);
          if (!lines.any(
                (l) =>
                    l['account'] == transit &&
                    number(l['debit']) == cost &&
                    number(l['credit']) == 0,
              ) ||
              !lines.any(
                (l) =>
                    l['account'] == inventory &&
                    number(l['credit']) == cost &&
                    number(l['debit']) == 0,
              )) {
            throw StateError('transit_journal_required');
          }
          if (store.get(
                StockBook.journalType,
                'failed-stock:$company:$orderId:${move.productId}',
              ) !=
              null) {
            throw StateError('failure_history_requires_review');
          }
          post(
            JournalEntry(
              id: 'failed-stock:$company:$orderId:${move.productId}',
              companyId: company,
              currency: move.currency,
              memo: 'إعادة مخزون فشل التسليم',
              bookedAt: at,
              lines: [
                JournalLine(account: inventory, debit: cost),
                JournalLine(account: transit, credit: cost),
              ],
            ),
          );
        }
        final restored = StockMove(
          id: 'failed-return:$company:$orderId:${move.productId}',
          companyId: company,
          warehouseId: move.warehouseId,
          productId: move.productId,
          kind: StockMoveKind.returnIn,
          quantity: move.quantity,
          unitCost: move.unitCost,
          totalCostMinor: move.totalCost,
          currency: move.currency,
          at: at,
        );
        store.put(
          type: StockBook.type,
          id: restored.id,
          payload: restored.toJson(),
        );
      }
      if (paid > 0) {
        final receipts = store
            .list(ReceiptRegister.type)
            .where(
              (r) =>
                  r['company_id'] == company &&
                  r['invoice_id'] == orderId &&
                  r['currency'] == bill['currency'],
            )
            .toList();
        if (receipts.fold<int>(0, (n, r) => n + number(r['amount_minor'])) !=
            paid) {
          throw StateError('advance_receipt_evidence_required');
        }
        final advances = account(company, 'customer_advances');
        for (final receipt in receipts) {
          final journal = store.get(
            StockBook.journalType,
            '${receipt['journal_id']}',
          );
          if (journal == null ||
              journal['company_id'] != company ||
              journal['currency'] != bill['currency']) {
            throw StateError('advance_receipt_evidence_required');
          }
          final amount = (journal['lines'] as List)
              .cast<Map>()
              .where((l) => l['account'] == advances)
              .fold<int>(
                0,
                (n, l) => n + number(l['credit']) - number(l['debit']),
              );
          if (amount != number(receipt['amount_minor'])) {
            throw StateError('advance_receipt_evidence_required');
          }
        }
      }
      if (paid > 0) {
        if (store.get(
              StockBook.journalType,
              'failed-credit:$company:$orderId',
            ) !=
            null) {
          throw StateError('failure_history_requires_review');
        }
        post(
          JournalEntry(
            id: 'failed-credit:$company:$orderId',
            companyId: company,
            currency: '${bill['currency']}',
            memo: 'تحويل الدفعة المقدمة إلى رصيد عميل بعد فشل التسليم',
            bookedAt: at,
            lines: [
              JournalLine(account: advanceAccount(company), debit: paid),
              JournalLine(
                account: account(company, ChartRole.customerCredits),
                credit: paid,
              ),
            ],
          ),
          customer: bill['customer_id']?.toString(),
        );
      }
      final closure = {
        'id': '$company:$orderId',
        'operation_id': operationId,
        'company_id': company,
        'order_id': orderId,
        'paid_minor': paid,
        'customer_credit_minor': paid,
        'currency': bill['currency'],
        'actor_id': actor,
        'reason': reason.trim(),
        'stock_return_confirmed': true,
        'cash_refunded': false,
        'created_at': at.toIso8601String(),
      };
      store.put(
        type: 'failed_delivery_closure',
        id: '$company:$orderId',
        payload: closure,
      );
      store.put(
        type: 'local_sales_invoice',
        id: '$company:$orderId',
        payload: {
          ...bill,
          'status': 'void',
          'balance_minor': 0,
          'customer_credit_minor':
              number(bill['customer_credit_minor'] ?? 0) + paid,
          'failed_delivery_closed': true,
        },
      );
      store.put(
        type: 'order',
        id: found.entityId,
        payload: {
          ...order,
          'status': 'cancelled',
          'failed_delivery_closed': true,
          'balance_minor': 0,
          'customer_credit_minor': paid,
        },
      );
      store.put(
        type: 'audit_event',
        id: 'failure-close:$company:$orderId',
        payload: {...closure, 'action': 'failed_delivery_closed'},
      );
      return closure;
    });
  }
}
