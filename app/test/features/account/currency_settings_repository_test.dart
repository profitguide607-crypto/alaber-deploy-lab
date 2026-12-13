import 'dart:convert';
import 'dart:typed_data';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/account/currency_settings_repository.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

class _CurrencyAdapter implements HttpClientAdapter {
  int requests = 0;
  bool offline = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests++;
    if (offline) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      );
    }
    final path = options.uri.path;
    final body = path.endsWith('/catalog/companies')
        ? [
            {'id': 'company-1', 'currency': 'YER'},
          ]
        : path.endsWith('/currencies')
        ? [
            {'code': 'YER', 'name_ar': 'ريال يمني', 'name_en': 'Yemeni Riyal'},
            {'code': 'USD', 'name_ar': 'دولار أمريكي', 'name_en': 'US Dollar'},
          ]
        : path.endsWith('/currencies/quote')
        ? {
            'sourceRate': {
              'numerator': 1,
              'denominator': 1,
              'effectiveAt': '2026-10-01T00:00:00.000Z',
            },
            'targetRate': {
              'numerator': 71,
              'denominator': 1,
              'effectiveAt': '2026-10-01T00:00:00.000Z',
            },
          }
        : path.endsWith('/currencies/rates')
        ? {
            'companyId': 'company-1',
            'currency': 'USD',
            'baseCurrency': 'YER',
            'numerator': 71,
            'denominator': 1,
            'effectiveAt': '2026-10-02T00:00:00.000Z',
          }
        : <String, dynamic>{};
    return ResponseBody.fromString(
      jsonEncode(body),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _SyncEnabledController extends NetworkSettingsController {
  @override
  NetworkSettings build() => const NetworkSettings.defaults().copyWith(
    mode: NetworkMode.hybrid,
    syncEnabled: true,
  );
}

class _Selection extends SelectedCompanyController {
  @override
  String? build() => 'company-1';
}

class _Session extends SessionController {
  _Session(this.user);
  final SessionUser user;
  @override
  Future<SessionUser?> build() async => user;
}

Future<ProviderContainer> _container(
  LocalDatabase database,
  _CurrencyAdapter adapter, {
  bool syncEnabled = false,
  bool localOnly = false,
}) async {
  final user = SessionUser(
    id: 'metadata-manager',
    email: 'metadata@example.invalid',
    isLocalOnly: localOnly,
    isLocalAdmin: localOnly,
    companyRoles: const {
      'company-1': CompanyRoleScope(permissions: ['companies:manage']),
    },
  );
  final store = LocalEntityStore(database);
  store.put(
    type: 'company',
    id: 'company-1',
    payload: {
      'id': 'company-1',
      'local_only': localOnly,
      'functional_currency': 'YER',
    },
  );
  if (localOnly) {
    store.put(type: 'session_user', id: user.id, payload: user.toJson());
  }
  final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
    ..httpClientAdapter = adapter;
  final container = ProviderContainer(
    overrides: [
      sessionProvider.overrideWith(() => _Session(user)),
      selectedCompanyProvider.overrideWith(_Selection.new),
      dioProvider.overrideWithValue(dio),
      localDatabaseProvider.overrideWith((ref) async => database),
      if (syncEnabled)
        networkSettingsProvider.overrideWith(_SyncEnabledController.new),
    ],
  );
  await container.read(localDatabaseProvider.future);
  await container.read(sessionProvider.future);
  return container;
}

void main() {
  test('parses decimal rates as reduced safe integers without doubles', () {
    final rate = CurrencyRateValue.fromDecimal('1.250000');
    expect(rate.numerator, 5);
    expect(rate.denominator, 4);
    expect(rate.display, '1.25');

    final small = CurrencyRateValue.fromDecimal('0.000001');
    expect(small.numerator, 1);
    expect(small.denominator, 1000000);
    expect(small.display, '0.000001');
  });

  test('rejects invalid precision, signs, zero, and unsafe values', () {
    for (final input in ['0', '-1', '+1', '1.1234567', '1e2', '1,2']) {
      expect(
        () => CurrencyRateValue.fromDecimal(input),
        throwsA(isA<FormatException>()),
        reason: input,
      );
    }
    expect(
      () => CurrencyRateValue.fromDecimal('9007199254740991.1'),
      throwsA(isA<FormatException>()),
    );
  });

  test('five fallback currencies remain stable and registered additions are separate', () {
    expect(supportedCurrencies.map((item) => item.code), [
      'YER',
      'SAR',
      'USD',
      'AED',
      'EUR',
    ]);
    expect(supportedCurrency('usd')?.code, 'USD');
    expect(supportedCurrency('GBP'), isNull);
  });

  test('display uses BigInt arithmetic for very large safe values', () {
    final rate = CurrencyRateValue.fromIntegers(maxSafeCurrencyInteger, 1);
    expect(rate.display, '$maxSafeCurrencyInteger');
  });

  test(
    'local_only never calls the API and never creates an outbox entry',
    () async {
      final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      final adapter = _CurrencyAdapter();
      final container = await _container(
        database,
        adapter,
        syncEnabled: true,
        localOnly: true,
      );
      addTearDown(() {
        container.dispose();
        database.close();
      });
      LocalEntityStore(database).put(
        type: CurrencySettingsRepository.companyEntityType,
        id: 'company-1',
        payload: {'local_only': true, 'functional_currency': 'YER'},
      );
      final saved = await container
          .read(currencySettingsRepositoryProvider)
          .setRate(
            companyId: 'company-1',
            functionalCurrency: 'YER',
            currency: 'USD',
            rate: '71',
          );
      expect(saved.pending, isFalse);
      final approved = LocalEntityStore(database)
          .list(CurrencySettingsRepository.rateEntityType)
          .single;
      expect(approved['approval_status'], 'approved');
      expect(approved['approved_by'], 'metadata-manager');
      expect(adapter.requests, 0);
      expect(database.pendingSyncOperations(), isEmpty);
    },
  );

  test('sync disabled stores a rate locally without API or outbox', () async {
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    final adapter = _CurrencyAdapter();
    final container = await _container(database, adapter);
    addTearDown(() {
      container.dispose();
      database.close();
    });
    final saved = await container
        .read(currencySettingsRepositoryProvider)
        .setRate(
          companyId: 'company-1',
          functionalCurrency: 'YER',
          currency: 'USD',
          rate: '71',
        );
    expect(saved.pending, isTrue);
    expect(adapter.requests, 0);
    expect(database.pendingSyncOperations(), isEmpty);
  });

  test('refreshes from the real currency catalog and quote contracts, then posts a rate', () async {
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    final adapter = _CurrencyAdapter();
    final container = await _container(database, adapter, syncEnabled: true);
    // No cached currency: exercise the initial remote refresh, not a stale-while-revalidate read.
    final store = LocalEntityStore(database);
    store.put(type: 'company', id: 'company-1', payload: {'id': 'company-1'});
    addTearDown(() {
      container.dispose();
      database.close();
    });
    final snapshot = await container.read(
      currencySettingsProvider('company-1').future,
    );
    expect(snapshot.source, 'api');
    expect(snapshot.status, 'current');
    expect(snapshot.functionalCurrency, 'YER');
    expect(snapshot.latestRate('USD')?.rate.display, '71');
    // The company directory remains authoritative for mutation validation.
    store.put(
      type: 'company',
      id: 'company-1',
      payload: {'id': 'company-1', 'functional_currency': 'YER'},
    );
    final saved = await container
        .read(currencySettingsRepositoryProvider)
        .setRate(
          companyId: 'company-1',
          functionalCurrency: 'YER',
          currency: 'USD',
          rate: '72',
          validFrom: DateTime.utc(2026, 10, 3),
        );
    expect(saved.pending, isFalse);
    expect(adapter.requests, 5);
    expect(database.pendingSyncOperations(), isEmpty);
  });

  test(
    'offline refresh returns local state and offline write remains retryable',
    () async {
      final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      final adapter = _CurrencyAdapter()..offline = true;
      final container = await _container(database, adapter, syncEnabled: true);
      addTearDown(() {
        container.dispose();
        database.close();
      });
      final snapshot = await container.read(
        currencySettingsProvider('company-1').future,
      );
      expect(snapshot.source, 'local');
      expect(snapshot.status, 'offline');
      final saved = await container
          .read(currencySettingsRepositoryProvider)
          .setRate(
            companyId: 'company-1',
            functionalCurrency: 'YER',
            currency: 'USD',
            rate: '71',
          );
      expect(saved.pending, isTrue);
      expect(database.pendingSyncOperations(), hasLength(1));
    },
  );
}
