import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:app/core/authorization/permission_policy.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/features/accounting/collection_agents.dart';
import 'package:app/features/accounting/default_chart_of_accounts.dart';
import 'package:app/features/accounting/local_sales_accounting.dart';
import 'package:app/features/accounting/receipt_voucher.dart';
import 'package:app/features/catalog/engine/catalog_stock.dart';
import 'package:app/features/orders/local_order_workflow.dart';
import 'package:app/features/shipping/delivery_categories.dart';

class OwnerSession extends SessionController {
  @override
  Future<SessionUser?> build() async => const SessionUser(
    id: 'owner',
    email: 'owner',
    isLocalAdmin: true,
    isLocalOnly: true,
  );
  void replace(SessionUser user) => state = AsyncData(user);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late LocalDatabase db;
  late LocalEntityStore store;
  late ProviderContainer c;
  late Map<String, dynamic> order;
  setUp(() async {
    db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    store = LocalEntityStore(db);
    store.put(
      type: 'company',
      id: 'a',
      payload: {'id': 'a', 'local_only': true},
    );
    store.put(
      type: 'currency',
      id: 'YER',
      payload: {'code': 'YER', 'minor_unit': 0},
    );
    store.put(
      type: 'currency',
      id: 'USD',
      payload: {'code': 'USD', 'minor_unit': 2},
    );
    store.put(
      type: 'session_user',
      id: 'owner',
      payload: {
        'id': 'owner',
        'email': 'owner',
        'is_local_admin': true,
        'is_local_only': true,
        'is_active': true,
      },
    );
    seedDefaultChart(store, companyId: 'a');
    AgentAccounts.seed(store, 'a');
    order = {
      'id': 'o',
      'company_id': 'a',
      'status': 'approved',
      'currency': 'YER',
      'subtotal_minor': 2000,
      'delivery_fee_minor': 500,
      'total_minor': 2500,
      'items': [
        {'quantity': 2, 'unit_price_minor': 1000, 'variantId': 'p'},
      ],
    };
    LocalSalesAccounting(store).issue(order);
    store.putAndQueue(
      type: 'order',
      id: 'o',
      scope: 'tenant-a',
      payload: order,
      operationId: 'initial-o',
      requestHash: 'initial-o',
    );
    c = ProviderContainer(
      overrides: [
        localDatabaseProvider.overrideWith((ref) async => db),
        sessionProvider.overrideWith(OwnerSession.new),
      ],
    );
    c.listen(localDatabaseProvider, (_, _) {}, fireImmediately: true);
    await c.read(localDatabaseProvider.future);
    await c.read(sessionProvider.future);
    await c.read(selectedCompanyProvider.notifier).waitUntilLoaded();
    c.read(selectedCompanyProvider.notifier).select('a');
  });
  tearDown(() {
    c.dispose();
    db.close();
  });

  test('scoped order routing survives an outstanding operation without duplicate rows', () async {
    final flow = c.read(localOrderWorkflowProvider);
    await flow.updateRouting(
      'o',
      collectorRole: 'collector_2',
      driverRole: 'driver_3',
      cashRole: 'wallet_2',
    );
    expect(
      store.getScoped('order', 'tenant-a', 'o')!['collector_account'],
      'collector_2',
    );
    expect(store.get('order', 'o'), isNull);
    expect(store.list('order'), hasLength(1));
    await flow.updateRouting(
      'o',
      collectorRole: '',
      driverRole: '',
      cashRole: '',
    );
    final row = store.getScoped('order', 'tenant-a', 'o')!;
    expect(row['collector_account'], '');
    expect(store.list('order'), hasLength(1));
  });

  test('hold blocks workflow receipt cancellation and shipment; release enables balanced receipt', () async {
    final flow = c.read(localOrderWorkflowProvider);
    await flow.setInvoiceHold('o', hold: true, reason: 'بانتظار المراجعة');
    final before = store.list(StockBook.journalType).length;
    await expectLater(
      flow.collect(
        id: 'o',
        amount: 500,
        destinationType: 'cash',
        destinationId: '',
        operationId: 'blocked',
      ),
      throwsStateError,
    );
    await expectLater(flow.transition('o', 'cancelled'), throwsStateError);
    await flow.transition('o', 'preparing');
    await expectLater(flow.transition('o', 'shipped'), throwsStateError);
    expect(store.list('local_collection'), isEmpty);
    expect(store.list(StockBook.journalType), hasLength(before));
    await flow.setInvoiceHold('o', hold: false);
    await flow.collect(
      id: 'o',
      amount: 2500,
      destinationType: 'cash',
      destinationId: '',
      operationId: 'paid',
    );
    final entry = store.get(StockBook.journalType, 'payment:a:paid')!;
    expect(entry['total_debit'], 2500);
    expect(entry['total_credit'], 2500);
    expect(LocalSalesAccounting(store).invoice('a', 'o')!['balance_minor'], 0);
    expect(store.list('order'), hasLength(1));
  });

  test(
    'guest and unprivileged session cannot change routing or hold',
    () async {
      (c.read(sessionProvider.notifier) as OwnerSession).replace(
        const SessionUser(id: 'other', email: 'other', isLocalOnly: true),
      );
      final flow = c.read(localOrderWorkflowProvider);
      await expectLater(
        flow.updateRouting('o', collectorRole: 'collector_1'),
        throwsStateError,
      );
      await expectLater(
        flow.setInvoiceHold('o', hold: true, reason: 'hold'),
        throwsStateError,
      );
      expect(
        store.getScoped('order', 'tenant-a', 'o')!['collector_account'],
        isNull,
      );
    },
  );

  test(
    'online routing remains blocked until a server contract exists',
    () async {
      store.put(
        type: 'company',
        id: 'a',
        payload: {'id': 'a', 'local_only': false},
      );
      await expectLater(
        c
            .read(localOrderWorkflowProvider)
            .updateRouting('o', cashRole: 'bank_1'),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'reason',
            'routing_online_contract_pending',
          ),
        ),
      );
    },
  );

  test(
    'all new admin routes are registered and fail closed for no permissions',
    () {
      const denied = SessionUser(id: 'none', email: 'none');
      final owner = c.read(sessionProvider).requireValue;
      for (final route in [
        '/admin/journals',
        '/admin/receipt-vouchers',
        '/admin/delivery-categories',
      ]) {
        expect(PermissionPolicy.isRegisteredAdministrativeRoute(route), isTrue);
        expect(PermissionPolicy.route(owner, route, companyId: 'a'), isTrue);
        expect(PermissionPolicy.route(denied, route, companyId: 'a'), isFalse);
      }
    },
  );

  test('voucher key reuse with a different amount cannot silently return old success', () {
    final service = ReceiptVoucherService(store);
    final at = DateTime.utc(2026, 10, 31);
    service.post(
      company: 'a',
      operationId: 'same',
      amountMinor: 100,
      currency: 'YER',
      at: at,
      actor: 'owner',
    );
    expect(
      () => service.post(
        company: 'a',
        operationId: 'same',
        amountMinor: 200,
        currency: 'YER',
        at: at,
        actor: 'owner',
      ),
      throwsStateError,
    );
    expect(service.total('a', 'YER'), 100);
  });

  test(
    'existing codes under noncanonical ids prevent duplicate agent creation',
    () {
      final second = LocalEntityStore(
        LocalDatabase.inMemoryForTest(sqlite3.openInMemory()),
      );
      addTearDown(second.database.close);
      second.put(
        type: 'ledger_account',
        id: 'imported-id',
        payload: {
          '_company': 'a',
          'code': '1181',
          'name_ar': 'اسم إداري محفوظ',
          'is_posting': 1,
        },
      );
      AgentAccounts.seed(second, 'a');
      expect(
        second.list('ledger_account').where((r) => r['code'] == '1181'),
        hasLength(1),
      );
      expect(
        second.get('ledger_account', 'imported-id')!['name_ar'],
        'اسم إداري محفوظ',
      );
      expect(AgentAccounts.seed(second, 'a'), 0);
    },
  );

  test('category overwrite cannot cross tenant boundaries and USD fee uses minor units', () {
    final row = DeliveryCategories.upsert(
      store,
      'a',
      id: 'cat',
      nameAr: 'توصيل',
      feeMinor: 125,
      currency: 'USD',
    );
    expect(row.formatFee(), '1.25 USD');
    expect(
      () => DeliveryCategories.upsert(
        store,
        'b',
        id: 'cat',
        nameAr: 'تغيير',
        feeMinor: 999,
        currency: 'USD',
      ),
      throwsStateError,
    );
    expect(DeliveryCategories.list(store, 'a').single.feeMinor, 125);
  });
  test(
    'voucher requires a supported currency and uses the edited account name',
    () {
      final id = DefaultChart.idFor('a', ChartRole.bank1);
      final account = store.get('ledger_account', id)!;
      store.put(
        type: 'ledger_account',
        id: id,
        payload: {...account, 'name_ar': 'حساب التشغيل', 'currencies': 'YER'},
      );
      store.put(
        type: 'currency',
        id: 'USD',
        payload: {'code': 'USD', 'minor_unit': 2},
      );
      final svc = ReceiptVoucherService(store);
      final at = DateTime.utc(2026, 10, 31);
      expect(
        () => svc.post(
          company: 'a',
          operationId: 'bad-currency',
          amountMinor: 500,
          currency: 'USD',
          at: at,
          actor: 'owner',
          destinationRole: ChartRole.bank1,
        ),
        throwsStateError,
      );
      expect(svc.list('a'), isEmpty);
      final row = svc.post(
        company: 'a',
        operationId: 'valid-bank',
        amountMinor: 500,
        currency: 'YER',
        at: at,
        actor: 'owner',
        destinationRole: ChartRole.bank1,
      );
      expect(row['memo'], contains('حساب التشغيل'));
      expect(row['destination_label'], 'حساب التشغيل');
    },
  );
}
