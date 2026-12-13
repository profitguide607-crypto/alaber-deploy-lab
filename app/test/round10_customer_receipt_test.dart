import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/features/accounting/default_chart_of_accounts.dart';
import 'package:app/features/accounting/local_sales_accounting.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/features/catalog/engine/catalog_stock.dart';
import 'package:app/features/customers/contact_identity.dart';
import 'package:app/features/customers/customer_registry_local.dart';
import 'package:app/features/orders/customer_receipt_service.dart';

const owner = SessionUser(id: 'visitor-a', email: '', isGuest: true, isLocalOnly: true);
const scope = 'account=visitor-a;company=c;warehouse=w';
void main() {
  late LocalDatabase db;
  late LocalEntityStore store;
  late LocalSalesAccounting accounting;
  late Map<String, dynamic> order;
  setUp(() {
    db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory()); store = LocalEntityStore(db);
    accounting = LocalSalesAccounting(store);
    store.put(type: 'company', id: 'c', payload: {'id': 'c', 'local_only': true});
    for (final account in DefaultChart.accounts) {
      store.put(type: 'ledger_account', id: 'c:${account.code}', payload: account.toRow('c'));
    }
    store.put(type: 'product', id: 'p', payload: {'id': 'p', 'company_id': 'c',
      'warehouse_id': 'w', 'stock_qty': 10, 'cost_price_minor': 600});
    order = {'id': 'o', 'company_id': 'c', 'warehouse_id': 'w', 'currency': 'YER',
      'owner_account_id': 'visitor-a', 'customer_id': 'buyer', 'status': 'shipped',
      'recognition_policy': 'on_receipt_v1', 'subtotal_minor': 2000,
      'delivery_fee_minor': 200, 'total_minor': 2200,
      'items': [{'variantId': 'p', 'quantity': 2, 'unit_price_minor': 1000}]};
    store.put(type: 'order', id: 'o', scope: scope, payload: order);
  });
  tearDown(() => db.close());
  Map<String, dynamic> receive({String mode = 'credit', String pledge = 'أتعهد بالسداد'}) =>
    CustomerReceiptService(store).confirm(company: 'c', orderId: 'o', scope: scope,
      actor: owner, mode: mode, undertaking: pledge);
  int balance(String role) => StockBook(store).trialBalance(companyId: 'c')[accounting.account('c', role)] ?? 0;
  void ship() { accounting.issue(order); accounting.ship(order); }
  test('new order approval does not recognize sale or customer debt', () {
    accounting.issue(order);
    expect(store.get(StockBook.journalType, 'sale:c:o'), isNull);
    expect(accounting.invoice('c', 'o')?['recognition_status'], 'awaiting_receipt');
  });
  test('dispatch transfers inventory into transit without COGS', () {
    ship();
    expect(balance(ChartRole.inventoryTransit), 1200);
    expect(balance(ChartRole.cogs), 0);
    expect(StockBook(store).availableQuantity(companyId: 'c', warehouseId: 'w', productId: 'p'), 8);
  });
  test('credit receipt recognizes sale and cost exactly once and closes only order session', () {
    ship(); receive();
    expect(balance(ChartRole.receivableGeneral), 2200);
    expect(balance(ChartRole.revenueStore), -2000);
    expect(balance(ChartRole.revenueShipping), -200);
    expect(balance(ChartRole.cogs), 1200);
    expect(balance(ChartRole.inventoryTransit), 0);
    expect(store.getScoped('order', scope, 'o')?['status'], 'delivered');
    expect(store.getScoped('order', scope, 'o')?['order_session_closed_at'], isNotNull);
    final n = store.list(StockBook.journalType).length;
    receive(); expect(store.list(StockBook.journalType).length, n);
    final trial = StockBook(store).trialBalance(companyId: 'c');
    expect(trial.values.fold<int>(0, (a, b) => a + b), 0);
  });
  test('prepayment is a liability until paid receipt without double cash', () {
    ship();
    accounting.collect(company: 'c', orderId: 'o', destinationId: '', destinationType: 'cash',
      amount: 2200, operationId: 'payment-one', actor: 'cashier');
    expect(balance('customer_advances'), -2200);
    expect(balance(ChartRole.receivableGeneral), 0);
    expect(balance(ChartRole.cashDrawer), 2200);
    receive(mode: 'paid', pledge: '');
    expect(balance('customer_advances'), 0);
    expect(balance(ChartRole.receivableGeneral), 0);
    expect(balance(ChartRole.cashDrawer), 2200);
    expect(store.list('receipt_voucher').length, 1);
  });
  test('partial prepayment leaves exactly the remaining receivable', () {
    ship(); accounting.collect(company: 'c', orderId: 'o', destinationId: '',
      destinationType: 'cash', amount: 700, operationId: 'part', actor: 'cashier');
    receive(); expect(balance(ChartRole.receivableGeneral), 1500);
    expect(balance('customer_advances'), 0);
  });
  test('unpaid order cannot be marked paid', () {
    ship(); expect(() => receive(mode: 'paid', pledge: ''), throwsStateError);
    expect(store.get('customer_receipt', 'c:o'), isNull);
    expect(store.get(StockBook.journalType, 'sale:c:o'), isNull);
  });
  test('credit requires undertaking and real shipment', () {
    accounting.issue(order); expect(() => receive(pledge: ''), throwsStateError);
    expect(() => receive(), throwsStateError);
    expect(store.get(StockBook.journalType, 'sale:c:o'), isNull);
  });
  test('another device cannot acknowledge an order by knowing the order id', () {
    ship();
    expect(() => CustomerReceiptService(store).confirm(company: 'c', orderId: 'o', scope: scope,
      actor: const SessionUser(id: 'visitor-b', email: '', isGuest: true),
      mode: 'credit', undertaking: 'تعهد'), throwsStateError);
    expect(store.get('customer_receipt', 'c:o'), isNull);
  });
  test('inactive owner cannot acknowledge', () {
    ship(); expect(() => CustomerReceiptService(store).confirm(company: 'c', orderId: 'o', scope: scope,
      actor: const SessionUser(id: 'visitor-a', email: '', isGuest: true, isActive: false),
      mode: 'credit', undertaking: 'تعهد'), throwsStateError);
  });
  test('recognition failure rolls back financial and acknowledgement writes', () {
    ship(); db.deleteEntity('ledger_account', 'c:${DefaultChart.codeFor(ChartRole.cogs)}');
    expect(() => receive(), throwsStateError);
    expect(store.get(StockBook.journalType, 'sale:c:o'), isNull);
    expect(store.get('customer_receipt', 'c:o'), isNull);
    expect(store.getScoped('order', scope, 'o')?['status'], 'shipped');
  });
  test('legacy issued invoice remains recognized with no duplicate journal', () {
    order.remove('recognition_policy');
    store.put(type: 'order', id: 'o', scope: scope, payload: order);
    ship(); final n = store.list(StockBook.journalType).length;
    receive(); expect(store.list(StockBook.journalType).length, n);
  });
  test('same acknowledgement key with changed undertaking conflicts', () {
    ship(); receive(); expect(() => receive(pledge: 'تعهد آخر'), throwsStateError);
  });
  test('pending sale cancellation before shipping needs no reversal', () {
    accounting.issue(order); accounting.cancel(order);
    expect(accounting.invoice('c', 'o')?['status'], 'void');
    expect(store.list(StockBook.journalType), isEmpty);
  });
  test('return of unrecognized shipment is blocked instead of invalid reversal', () {
    ship(); expect(() => accounting.requestSalesReturn(company: 'c', orderId: 'o',
      operationId: 'ret', quantities: {'p': 1}, reason: 'سبب مرتجع واضح', actor: 'staff'), throwsStateError);
  });
  test('email and international phone accepted; malformed contact rejected', () {
    expect(ContactIdentity.valid('buyer@example.test'), isTrue);
    expect(ContactIdentity.valid('+962 790 000 000'), isTrue);
    expect(ContactIdentity.valid('x@'), isFalse);
    expect(ContactIdentity.valid('abc'), isFalse);
  });
  test('same email can identify two separate owned records without merging', () {
    final rows = <Map<String, dynamic>>[];
    final registry = CustomerRegistry((_) => rows.firstOrNull, (_, row) => rows.add(row));
    final a = registry.register(name: 'A', phone: 'buyer@example.test', sequence: 1, companyId: 'c', ownerAccountId: 'one');
    final b = registry.register(name: 'B', phone: 'buyer@example.test', sequence: 2, companyId: 'c', ownerAccountId: 'two');
    expect(a['id'], isNot(b['id'])); expect(b['email'], 'buyer@example.test');
    expect(a['owner_account_id'], 'one');
  });
  test('autofill only reads same owner and company, not other accounts', () {
    for (final c in ['c', 'd']) {
      for (final o in ['visitor-a', 'visitor-b']) {
        store.put(type: 'customer', id: '$c:$o', payload: {'id': '$c:$o',
          'company_id': c, 'owner_account_id': o, 'phone': '777408477', 'name': o});
      }
    }
    final rows = ContactIdentity.ownedMatches(store, owner: 'visitor-a', company: 'c', contact: '+967777408477');
    expect(rows, hasLength(1)); expect(rows.single['id'], 'c:visitor-a');
  });
}
