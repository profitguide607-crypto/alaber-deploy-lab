part of 'local_sales_accounting.dart';

extension LocalRefundSettlement on LocalSalesAccounting {
  List<Map<String, dynamic>> refundAssets(
    String company,
    String currency,
  ) => store
      .list('ledger_account')
      .where((r) {
        final codes =
            '${r['currencies'] ?? r['supported_currencies'] ?? r['currency'] ?? ''}'
                .split(RegExp(r'[^A-Z]+'));
        final role = '${r['role'] ?? ''}';
        final linked =
            store
                .list('bank_account')
                .any(
                  (a) =>
                      a['_company'] == company &&
                      (a['ledgerAccountId'] ?? a['ledger_account_id']) ==
                          r['id'] &&
                      (a['is_active'] == true || a['is_active'] == 1),
                ) ||
            store
                .list('wallet_account')
                .any(
                  (a) =>
                      a['_company'] == company &&
                      (a['ledgerAccountId'] ?? a['ledger_account_id']) ==
                          r['id'] &&
                      (a['is_active'] == true || a['is_active'] == 1),
                );
        return (r['_company'] ?? r['company_id']) == company &&
            r['account_type'] == 'asset' &&
            (r['is_posting'] == 1 || r['is_posting'] == true) &&
            (r['is_active'] == 1 || r['is_active'] == true) &&
            codes.contains(currency) &&
            (role == 'cash_drawer' ||
                role.startsWith('bank_') ||
                role.startsWith('wallet_') ||
                linked);
      })
      .map(
        (r) => {
          'id': r['id'] ?? '$company:${r['code']}',
          'code': r['code'],
          'name_ar': r['name_ar'] ?? r['nameAr'] ?? r['code'],
          'role': r['role'],
        },
      )
      .toList();
  Map<String, dynamic> localAftercareSummary(String company, String orderId) {
    final bill = invoice(company, orderId);
    if (bill == null) throw StateError('invoice_required');
    final order = OrderRouting.resolve(store, company, orderId).row;
    final requests = store
        .list('local_refund_request')
        .where((r) => r['company_id'] == company && r['order_id'] == orderId)
        .toList();
    final events = store
        .list('local_refund_event')
        .where((r) => r['company_id'] == company && r['order_id'] == orderId)
        .toList();
    int reserved = 0;
    for (final request in requests) {
      final terminal = events
          .where(
            (e) =>
                e['request_id'] == request['id'] &&
                ['posted', 'not_sent'].contains(e['kind']),
          )
          .toList();
      if (terminal.length > 1) {
        throw StateError('refund_history_requires_review');
      }
      final uncertain = events.any(
        (e) => e['request_id'] == request['id'] && e['kind'] == 'uncertain',
      );
      request['status'] = terminal.isEmpty
          ? (uncertain ? 'uncertain' : 'reserved')
          : terminal.single['kind'];
      if (terminal.isEmpty) reserved += number(request['amount_minor']);
    }
    final remaining = number(bill['customer_credit_minor'] ?? 0);
    if (remaining < reserved || reserved < 0) {
      throw StateError('refund_history_requires_review');
    }
    return {
      'companyId': company,
      'orderId': orderId,
      'invoiceId': bill['id'],
      'warehouseId': bill['warehouse_id'],
      'currency': bill['currency'],
      'paidMinor': bill['paid_minor'],
      'totalMinor': bill['total_minor'],
      'orderStatus': order['status'],
      'awaitingReceipt': awaitsReceipt(bill),
      'shipment': {'status': order['shipment_status']},
      'balance': {
        'outstanding_minor': bill['balance_minor'],
        'available_minor': remaining - reserved,
        'reserved_minor': reserved,
        'refunded_minor': number(bill['refunded_minor'] ?? 0),
        'failure_closure_id': store.get(
          'failed_delivery_closure',
          '$company:$orderId',
        )?['id'],
      },
      'requests': requests,
      'events': events,
      'assetAccounts': refundAssets(company, '${bill['currency']}'),
      'payoutMode': 'manual_evidence_recording_only',
      'providerTransferInitiated': false,
    };
  }

  Map<String, dynamic> reserveRefund({
    required String company,
    required String orderId,
    required String key,
    required Map<String, dynamic> input,
    required String actor,
  }) => store.database.transaction(() {
    final id = '$company:$key', old = store.get('local_refund_request', id);
    if (old != null) {
      if (old['order_id'] != orderId ||
          old['actor_id'] != actor ||
          old['amount_minor'] != input['amountMinor'] ||
          old['asset_account_id'] != input['assetAccountId'] ||
          old['reason'] != input['reason']) {
        throw StateError('idempotency_conflict');
      }
      return old;
    }
    final summary = localAftercareSummary(company, orderId);
    final amount = input['amountMinor'];
    if (key.length < 16 ||
        amount is! int ||
        amount <= 0 ||
        amount > 9007199254740991 ||
        amount > (summary['balance'] as Map)['available_minor'] ||
        (input['reason']?.toString().trim().length ?? 0) < 10 ||
        (input['reason']?.toString().length ?? 0) > 1000) {
      throw StateError('refund_amount_invalid');
    }
    if (!(summary['assetAccounts'] as List).any(
      (a) => a['id'] == input['assetAccountId'],
    )) {
      throw StateError('refund_destination_invalid');
    }
    final row = {
      'id': key,
      'company_id': company,
      'order_id': orderId,
      'actor_id': actor,
      'amount_minor': amount,
      'asset_account_id': input['assetAccountId'],
      'reason': input['reason'],
      'currency': summary['currency'],
      'created_at': DateTime.now().toUtc().toIso8601String(),
    };
    store.put(type: 'local_refund_request', id: id, payload: row);
    store.put(
      type: 'audit_event',
      id: 'refund-reserved:$company:$key',
      payload: {...row, 'action': 'refund_reserved', 'payout_initiated': false},
    );
    return row;
  });
  Map<String, dynamic> refundEvent({
    required String company,
    required String orderId,
    required String requestId,
    required String key,
    required Map<String, dynamic> input,
    required String actor,
  }) => store.database.transaction(() {
    final old = store.get('local_refund_event', '$company:$key');
    if (old != null) {
      if (old['request_id'] != requestId ||
          old['actor_id'] != actor ||
          old['kind'] != input['kind'] ||
          old['confirmed_executed'] != (input['confirmedExecuted'] == true) ||
          old['note'] != input['note'] ||
          old['evidence_reference'] !=
              (input['evidenceReference'] ?? '')
                  .toString()
                  .trim()
                  .toUpperCase()) {
        throw StateError('idempotency_conflict');
      }
      return old;
    }
    final request = store.get('local_refund_request', '$company:$requestId');
    if (request == null || request['order_id'] != orderId) {
      throw StateError('refund_request_missing');
    }
    if (store
        .list('local_refund_event')
        .any(
          (r) =>
              r['company_id'] == company &&
              r['request_id'] == requestId &&
              ['posted', 'not_sent'].contains(r['kind']),
        )) {
      throw StateError('refund_already_settled');
    }
    final kind = input['kind'];
    final note = '${input['note'] ?? ''}'.trim();
    if (!['uncertain', 'posted', 'not_sent'].contains(kind) ||
        note.length < 10 ||
        note.length > 1000) {
      throw StateError('refund_evidence_required');
    }
    if (kind != 'uncertain' && request['actor_id'] == actor) {
      throw StateError('independent_reviewer_required');
    }
    final reference = '${input['evidenceReference'] ?? ''}'
        .trim()
        .toUpperCase();
    if (kind == 'posted') {
      if (input['confirmedExecuted'] != true ||
          !RegExp(r'^[A-Z0-9][A-Z0-9._:/-]{5,119}$').hasMatch(reference)) {
        throw StateError('refund_evidence_required');
      }
      final asset = refundAssets(
        company,
        '${request['currency']}',
      ).where((a) => a['id'] == request['asset_account_id']).toList();
      if (asset.length != 1) throw StateError('refund_destination_invalid');
      if (store
          .list('local_refund_event')
          .any(
            (e) =>
                e['company_id'] == company &&
                e['asset_account_id'] == request['asset_account_id'] &&
                e['evidence_reference'] == reference &&
                e['kind'] == 'posted',
          )) {
        throw StateError('refund_reference_used');
      }
      final bill = invoice(company, orderId)!;
      final amount = number(request['amount_minor']);
      localAftercareSummary(company, orderId);
      if (amount > number(bill['customer_credit_minor'] ?? 0)) {
        throw StateError('refund_amount_invalid');
      }
      if (store.get(
            StockBook.journalType,
            'refund-settle:$company:$requestId',
          ) !=
          null) {
        throw StateError('refund_history_requires_review');
      }
      post(
        JournalEntry(
          id: 'refund-settle:$company:$requestId',
          companyId: company,
          currency: '${request['currency']}',
          memo: 'صرف يدوي موثق من رصيد العميل',
          bookedAt: DateTime.now().toUtc(),
          lines: [
            JournalLine(
              account: account(company, ChartRole.customerCredits),
              debit: amount,
            ),
            JournalLine(account: '${asset.single['code']}', credit: amount),
          ],
        ),
        customer: bill['customer_id']?.toString(),
      );
      store.put(
        type: 'local_sales_invoice',
        id: '$company:$orderId',
        payload: {
          ...bill,
          'customer_credit_minor':
              number(bill['customer_credit_minor']) - amount,
          'refunded_minor': number(bill['refunded_minor'] ?? 0) + amount,
        },
      );
    }
    final row = {
      'id': key,
      'company_id': company,
      'order_id': orderId,
      'request_id': requestId,
      'kind': kind,
      'confirmed_executed': input['confirmedExecuted'] == true,
      'journal_id': kind == 'posted'
          ? 'refund-settle:$company:$requestId'
          : null,
      'note': note,
      'actor_id': actor,
      'asset_account_id': request['asset_account_id'],
      'evidence_reference': reference,
      'created_at': DateTime.now().toUtc().toIso8601String(),
      'provider_transfer_initiated': false,
    };
    store.put(type: 'local_refund_event', id: '$company:$key', payload: row);
    store.put(
      type: 'audit_event',
      id: 'refund-event:$company:$key',
      payload: {...row, 'action': 'refund_$kind'},
    );
    return row;
  });
}
