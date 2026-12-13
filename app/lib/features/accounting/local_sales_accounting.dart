import 'receipt_register.dart';
import 'sales_return_inspection.dart';
import 'local_sales_tax.dart';
import 'local_sales_tax_policy.dart';
import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../catalog/engine/catalog_stock.dart';
import 'default_chart_of_accounts.dart';
import 'local_journal.dart';
import '../orders/order_routing.dart';

part 'sales_aftercare_posting.dart';
part 'local_sales_invoice_issue.dart';
part 'sales_receipt_posting.dart';
part 'sales_aftercare_refunds.dart';
part 'sales_failed_delivery.dart';
part 'sales_refund_settlement.dart';
part 'local_return_inspection.dart';

/// Adapter for existing order records, StockBook and journal format. No second
/// cart/order repository. Amounts remain integer minor units of the currency.
class LocalSalesAccounting {
  LocalSalesAccounting(this.store);
  final LocalEntityStore store;
  String account(String company, String role) {
    final rows = store
        .list('ledger_account')
        .where(
          (r) =>
              r['_company'] == company &&
              r['role'] == role &&
              (r['is_active'] == 1 || r['is_active'] == true) &&
              (r['is_posting'] == 1 || r['is_posting'] == true),
        )
        .toList();
    if (rows.length != 1) {
      throw StateError('ledger_role_requires_configuration');
    }
    return rows.single['code'].toString();
  }

  int number(Object? value) =>
      value is int ? value : int.tryParse('$value') ?? -1;
  Map<String, dynamic>? invoice(String company, String orderId) =>
      store.get('local_sales_invoice', '$company:$orderId');

  void ship(Map<String, dynamic> order) {
    final company = '${order['company_id']}';
    final warehouse = '${order['warehouse_id']}';
    final id = '${order['id']}';
    if (invoice(company, id) == null) throw StateError('invoice_required');
    if (invoice(company, id)?['invoice_hold'] == true) {
      throw StateError('invoice_on_hold');
    }
    final book = StockBook(store);
    final oldMoves = book
        .moves(companyId: company)
        .where((m) => m.id.startsWith('sale:$company:$id:'))
        .toList();
    if (oldMoves.isNotEmpty) {
      final items = (order['items'] as List).whereType<Map>().toList();
      if (items.length != oldMoves.length ||
          items
                  .map((item) => '${item['variantId'] ?? item['variant_id']}')
                  .toSet()
                  .length !=
              items.length ||
          items.any(
            (item) =>
                oldMoves
                    .where(
                      (m) =>
                          m.productId ==
                              '${item['variantId'] ?? item['variant_id']}' &&
                          m.kind == StockMoveKind.sale &&
                          m.warehouseId == warehouse &&
                          m.currency == order['currency'] &&
                          m.quantity == number(item['quantity']),
                    )
                    .length !=
                1,
          )) {
        throw StateError('shipment_history_requires_review');
      }
      return; // Retry never reprices an already issued movement.
    }
    final moves = <StockMove>[];
    final needed = <String, int>{};
    for (final item in (order['items'] as List).whereType<Map>()) {
      final product = '${item['variantId'] ?? item['variant_id'] ?? ''}';
      final quantity = number(item['quantity']);
      final row = store.get('product', product);
      if (quantity <= 0 ||
          row == null ||
          row['company_id'] != company ||
          row['warehouse_id'] != warehouse) {
        throw StateError('order_product_invalid');
      }
      if (needed.containsKey(product)) {
        throw StateError('duplicate_order_product');
      }
      needed[product] = quantity;
      final valuation = book.valuation(
        companyId: company,
        warehouseId: warehouse,
        productId: product,
        currency: '${order['currency']}',
        inventoryAccount: account(company, ChartRole.inventoryMain),
      );
      final cost = valuation.costFor(quantity);
      moves.add(
        StockMove(
          id: 'sale:$company:$id:$product',
          companyId: company,
          warehouseId: warehouse,
          productId: product,
          kind: StockMoveKind.sale,
          quantity: quantity,
          unitCost: valuation.displayUnitCost,
          totalCostMinor: cost,
          currency: '${order['currency']}',
          at: DateTime.now().toUtc(),
        ),
      );
    }
    if (moves.isEmpty) throw StateError('order_products_required');
    if (moves.isNotEmpty &&
        moves.every((m) => store.get(StockBook.type, m.id) != null)) {
      return;
    }
    for (final product in needed.keys) {
      if (book.sellableQuantity(
            companyId: company,
            warehouseId: warehouse,
            productId: product,
            exceptOrder: id,
          ) <
          needed[product]!) {
        throw StateError('insufficient_stock');
      }
    }
    store.database.transaction(() {
      for (final move in moves) {
        if (awaitsReceipt(invoice(company, id)!)) {
          book.postWithEntry(move, shipmentEntry(move));
        } else {
          book.postWithEntry(
            move,
            move.toEntry(
              inventory: account(company, ChartRole.inventoryMain),
              cogs: account(company, ChartRole.cogs),
            ),
          );
        }
      }
    });
  }

  void cancel(Map<String, dynamic> order) {
    final company = '${order['company_id']}';
    final id = '${order['id']}';
    final row = invoice(company, id);
    if (row == null || row['status'] == 'void') return;
    if (row['invoice_hold'] == true) throw StateError('invoice_on_hold');
    if (number(row['paid_minor']) > 0) {
      throw StateError('refund_required_before_cancel');
    }
    if (store
        .list(StockBook.type)
        .any((m) => '${m['id']}'.startsWith('sale:$company:$id:'))) {
      throw StateError('warehouse_return_required_before_cancel');
    }
    final original = store.get(StockBook.journalType, 'sale:$company:$id');
    if (original == null && awaitsReceipt(row)) {
      store.put(
        type: 'local_sales_invoice',
        id: '$company:$id',
        payload: {...row, 'status': 'void', 'balance_minor': 0},
      );
      return;
    }
    if (original == null) throw StateError('invoice_journal_missing');
    post(
      JournalEntry(
        id: 'void:$company:$id',
        companyId: company,
        currency: '${row['currency']}',
        memo: 'إلغاء فاتورة قبل الشحن',
        bookedAt: DateTime.now().toUtc(),
        lines: [
          for (final line in (original['lines'] as List).whereType<Map>())
            JournalLine(
              account: '${line['account']}',
              debit: number(line['credit']),
              credit: number(line['debit']),
            ),
        ],
      ),
      customer: row['customer_id']?.toString(),
    );
    store.put(
      type: 'local_sales_invoice',
      id: '$company:$id',
      payload: {...row, 'status': 'void', 'balance_minor': 0},
    );
  }

  Map<String, dynamic> collect({
    required String company,
    required String orderId,
    required String destinationId,
    required String destinationType,
    required int amount,
    required String operationId,
    required String actor,
  }) {
    final old = store.get('local_collection', '$company:$operationId');
    if (old != null) {
      if (old['order_id'] != orderId ||
          old['amount_minor'] != amount ||
          old['destination_id'] != destinationId ||
          old['destination_type'] != destinationType) {
        throw StateError('idempotency_conflict');
      }
      return old;
    }
    if (store.get('failed_delivery_closure', '$company:$orderId') != null) {
      throw StateError('failed_delivery_closed');
    }
    final row = invoice(company, orderId);
    if (row == null || row['status'] == 'void') {
      throw StateError('invoice_required');
    }
    if (row['invoice_hold'] == true) throw StateError('invoice_on_hold');
    if (amount <= 0 || amount > number(row['balance_minor'])) {
      throw StateError('payment_amount_invalid');
    }
    if (!{'bank_account', 'wallet_account', 'cash'}.contains(destinationType)) {
      throw StateError('payment_destination_invalid');
    }
    String cash;
    if (destinationType == 'cash') {
      final orders = store
          .list('order')
          .where((r) => r['id'] == orderId && r['company_id'] == company)
          .toList();
      if (orders.length > 1) {
        throw StateError('duplicate_order_requires_review');
      }
      final routed = orders.isEmpty
          ? ''
          : '${orders.single['cash_account'] ?? ''}';
      if (routed.isNotEmpty && !OrderRouting.cashRoles.contains(routed)) {
        throw StateError('payment_destination_invalid');
      }
      cash = routed.isEmpty
          ? account(company, ChartRole.cashDrawer)
          : account(company, routed);
    } else {
      final destinations = store
          .list(destinationType)
          .where(
            (r) =>
                r['id'] == destinationId &&
                (r['_company'] ?? r['company_id']) == company &&
                (r['is_active'] == true || r['is_active'] == 1),
          )
          .toList();
      if (destinations.length != 1) {
        throw StateError('payment_destination_invalid');
      }
      final destination = destinations.single;
      final ledgerId =
          '${destination['ledger_account_id'] ?? destination['ledgerAccountId'] ?? ''}';
      final ledger = store.get('ledger_account', ledgerId);
      if (ledger == null ||
          ledger['_company'] != company ||
          !(ledger['is_posting'] == 1 || ledger['is_posting'] == true) ||
          !(ledger['is_active'] == 1 || ledger['is_active'] == true) ||
          ledger['account_type'] != 'asset') {
        throw StateError('payment_ledger_required');
      }
      // Receiving-account routing never converts the invoice. Only a configured
      // supported currency can be posted to this ledger.
      final supported = '${ledger['currencies'] ?? ledger['currency'] ?? ''}'
          .split(RegExp(r'[^A-Z]+'));
      if (!supported.contains(row['currency'])) {
        throw StateError('payment_currency_mismatch');
      }
      cash = '${ledger['code']}';
    }
    final ledgers = store
        .list('ledger_account')
        .where(
          (l) =>
              (l['_company'] ?? l['company_id']) == company &&
              '${l['code']}' == cash,
        )
        .toList();
    if (ledgers.length != 1 ||
        !'${ledgers.single['currencies'] ?? ledgers.single['currency'] ?? ''}'
            .split(RegExp(r'[^A-Z]+'))
            .contains(row['currency'])) {
      throw StateError('payment_currency_mismatch');
    }
    final receipt = {
      'id': operationId,
      'company_id': company,
      'order_id': orderId,
      'customer_id': row['customer_id'],
      'currency': row['currency'],
      'amount_minor': amount,
      'destination_id': destinationId,
      'destination_type': destinationType,
      'actor_id': actor,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    };
    store.database.transaction(() {
      final custody = number(row['custody_outstanding_minor'] ?? 0);
      final allocation = amount < custody ? amount : custody;
      final receivable = awaitsReceipt(row)
          ? advanceAccount(company)
          : account(company, ChartRole.receivableGeneral);
      final entry = JournalEntry(
        id: 'payment:$company:$operationId',
        companyId: company,
        currency: '${row['currency']}',
        memo: 'تحصيل فاتورة ${row['invoice_number']}',
        bookedAt: DateTime.now().toUtc(),
        lines: [
          JournalLine(account: cash, debit: amount),
          if (allocation > 0)
            JournalLine(
              account: '${row['custody_account_code']}',
              credit: allocation,
            ),
          if (amount > allocation)
            JournalLine(account: receivable, credit: amount - allocation),
        ],
      );
      post(entry, customer: row['customer_id']?.toString());
      final registered = ReceiptRegister(store).record(
        company: company,
        operationId: 'invoice:$operationId',
        journalId: entry.id,
        source: 'invoice',
        at: entry.bookedAt,
        data: {
          ...receipt,
          'invoice_id': orderId,
          'invoice_number': row['invoice_number'],
          'destination_account': cash,
          'destination_role': ledgers.single['role'],
          'minor_unit':
              (store.get('currency', '${row['currency']}')?['minor_unit']
                      as num?)
                  ?.toInt() ??
              ('${row['currency']}' == 'YER' ? 0 : 2),
          'settlement_status': 'allocated',
          'memo': entry.memo,
        },
      );
      receipt['voucher_number'] = registered['voucher_number'];
      receipt['receipt_id'] = registered['id'];
      store.put(
        type: 'local_collection',
        id: '$company:$operationId',
        payload: receipt,
      );
      final paid = number(row['paid_minor']) + amount;
      final payable =
          number(row['total_minor']) - number(row['returned_minor'] ?? 0);
      final custodyUsed = amount < number(row['custody_outstanding_minor'] ?? 0)
          ? amount
          : number(row['custody_outstanding_minor'] ?? 0);
      store.put(
        type: 'local_sales_invoice',
        id: '$company:$orderId',
        payload: {
          ...row,
          'paid_minor': paid,
          'balance_minor': payable - paid,
          'custody_outstanding_minor':
              number(row['custody_outstanding_minor'] ?? 0) - custodyUsed,
          'payment_status': paid == payable ? 'paid' : 'partially_paid',
        },
      );
    });
    return receipt;
  }

  void post(JournalEntry entry, {String? customer}) {
    if (!entry.isBalanced) throw StateError('unbalanced_journal');
    var debit = BigInt.zero, credit = BigInt.zero;
    final limit = BigInt.from(9007199254740991);
    for (final line in entry.lines) {
      if (line.debit < 0 ||
          line.credit < 0 ||
          (line.debit > 0 && line.credit > 0)) {
        throw StateError('journal_line_invalid');
      }
      debit += BigInt.from(line.debit);
      credit += BigInt.from(line.credit);
    }
    if (debit != credit ||
        debit > limit ||
        credit > limit ||
        !RegExp(r'^[A-Z]{3}$').hasMatch(entry.currency)) {
      throw StateError('journal_amount_or_currency_invalid');
    }
    final previous = store.get(StockBook.journalType, entry.id);
    if (previous != null) {
      final priorLines = (previous['lines'] as List? ?? [])
          .whereType<Map>()
          .toList();
      if (previous['company_id'] != entry.companyId ||
          previous['currency'] != entry.currency ||
          previous['customer_id'] != customer ||
          priorLines.length != entry.lines.length) {
        throw StateError('journal_idempotency_conflict');
      }
      for (var i = 0; i < entry.lines.length; i++) {
        final line = entry.lines[i], old = priorLines[i];
        if (old['account'] != line.account ||
            old['debit'] != line.debit ||
            old['credit'] != line.credit) {
          throw StateError('journal_idempotency_conflict');
        }
      }
      return;
    }
    final accounts = store
        .list('ledger_account')
        .where(
          (r) =>
              r['_company'] == entry.companyId &&
              (r['is_posting'] == 1 || r['is_posting'] == true) &&
              (r['is_active'] == 1 || r['is_active'] == true) &&
              '${r['currencies'] ?? r['supported_currencies'] ?? r['currency'] ?? ''}'
                  .split(RegExp(r'[^A-Z]+'))
                  .contains(entry.currency),
        )
        .map((r) => '${r['code']}')
        .toSet();
    if (entry.lines.any((l) => !accounts.contains(l.account))) {
      throw StateError('posting_account_invalid');
    }
    store.put(
      type: StockBook.journalType,
      id: entry.id,
      payload: {
        'id': entry.id,
        'company_id': entry.companyId,
        'customer_id': customer,
        'currency': entry.currency,
        'memo': entry.memo,
        'entry_number': entry.entryNumber,
        'booked_at': entry.bookedAt.toIso8601String(),
        'total_debit': entry.totalDebit,
        'total_credit': entry.totalCredit,
        'immutable': true,
        'lines': [
          for (final l in entry.lines)
            {
              'account': l.account,
              'debit': l.debit,
              'credit': l.credit,
              'memo': l.memo,
            },
        ],
      },
    );
  }
}
