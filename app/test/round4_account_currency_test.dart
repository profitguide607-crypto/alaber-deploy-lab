import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/features/accounting/default_chart_of_accounts.dart';
import 'package:app/features/accounting/payment_destination_store.dart';
import 'package:app/features/accounting/account_currencies_repository.dart';

class _Owner extends SessionController {
  @override
  Future<SessionUser?> build() async => const SessionUser(
    id: 'owner',
    email: 'owner',
    isLocalAdmin: true,
    isLocalOnly: true,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late LocalDatabase db;
  late LocalEntityStore store;
  late ProviderContainer c;
  late String ledger;
  setUp(() async {
    db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    store = LocalEntityStore(db);
    for (final company in ['a', 'b']) {
      store.put(
        type: 'company',
        id: company,
        payload: {'id': company, 'local_only': true},
      );
      seedDefaultChart(store, companyId: company);
    }
    for (final code in ['YER', 'USD']) {
      store.put(
        type: 'currency',
        id: code,
        payload: {
          'id': code,
          'code': code,
          'minor_unit': code == 'YER' ? 0 : 2,
        },
      );
    }
    ledger = DefaultChart.idFor('a', ChartRole.bank1);
    store.put(
      type: 'ledger_account',
      id: ledger,
      payload: {
        ...store.get('ledger_account', ledger)!,
        'currencies': 'YER,USD',
      },
    );
    c = ProviderContainer(
      overrides: [
        localDatabaseProvider.overrideWith((ref) async => db),
        sessionProvider.overrideWith(_Owner.new),
      ],
    );
    await c.read(sessionProvider.future);
  });
  tearDown(() {
    c.dispose();
    db.close();
  });
  Map<String, dynamic> input(List<String> codes) => {
    'code': 'BANK-1',
    'nameAr': 'حساب اختبار',
    'nameEn': 'Test account',
    'bankName': 'بنك اختبار',
    'accountLast4': '1234',
    'ledgerAccountId': ledger,
    'supportedCurrencies': codes,
  };
  test('two selected currencies use one destination and do not duplicate ledger accounts', () async {
    final count = store.list('ledger_account').length;
    final row = await c
        .read(paymentDestinationStoreProvider)
        .create('bank_account', 'a', input(['USD', 'YER', 'USD']));
    expect(paymentCurrencyCodes(row['supported_currencies']).toSet(), {
      'USD',
      'YER',
    });
    expect(store.list('bank_account').length, 1);
    expect(store.list('ledger_account').length, count);
    final currencies = await c
        .read(accountCurrenciesRepositoryProvider)
        .list('a', 'bank', '${row['id']}');
    expect(currencies.map((e) => e.currency).toSet(), {'USD', 'YER'});
  });
  test('unsupported or unregistered currencies and cross-company ledger are rejected before write', () async {
    final destinations = c.read(paymentDestinationStoreProvider);
    for (final codes in [
      <String>[],
      ['EUR'],
      ['XYZ'],
      ['USD', 'invalid'],
    ]) {
      await expectLater(
        destinations.create('bank_account', 'a', input(codes)),
        throwsStateError,
      );
    }
    await expectLater(
      destinations.create('bank_account', 'a', {
        ...input(['USD']),
        'ledgerAccountId': DefaultChart.idFor('b', ChartRole.bank1),
      }),
      throwsStateError,
    );
    expect(store.list('bank_account'), isEmpty);
  });
  test('reusing the same ledger creates no second bank account', () async {
    final destinations = c.read(paymentDestinationStoreProvider);
    await destinations.create('bank_account', 'a', input(['USD']));
    await expectLater(
      destinations.create('bank_account', 'a', {
        ...input(['YER']),
        'code': 'BANK-2',
      }),
      throwsStateError,
    );
    expect(store.list('bank_account').length, 1);
  });
  test('published method currency cannot be removed and currencies cannot become empty', () async {
    final row = await c
        .read(paymentDestinationStoreProvider)
        .create('bank_account', 'a', input(['USD', 'YER']));
    final id = '${row['id']}';
    store.put(
      type: 'payment_method',
      id: 'a:method',
      payload: {
        'id': 'method',
        'company_id': 'a',
        'destination_type': 'bank_account',
        'destination_id': id,
        'currency': 'USD',
        'is_active': true,
      },
    );
    final repository = c.read(accountCurrenciesRepositoryProvider);
    await expectLater(
      repository.remove('a', 'bank', id, 'USD'),
      throwsStateError,
    );
    await repository.remove('a', 'bank', id, 'YER');
    expect((await repository.list('a', 'bank', id)).single.currency, 'USD');
    await expectLater(repository.add('a', 'bank', id, 'XYZ'), throwsStateError);
  });
}
