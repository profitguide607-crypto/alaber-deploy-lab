import 'package:app/core/database/local_database.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/accounting/payment_destination_store.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/features/catalog/storefront_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// Sentinel only: no database construction, file, SQLite or successful IO.
class _NoDatabase implements LocalDatabase {
  int attempts = 0;
  @override
  dynamic noSuchMethod(Invocation invocation) {
    attempts++;
    throw StateError('io_prohibited');
  }
}

class _Selection extends SelectedCompanyController {
  @override
  String? build() => 'A';
  void change() => state = 'B';
}

class _Session extends SessionController {
  @override
  Future<SessionUser?> build() async =>
      const SessionUser(id: 'viewer', email: '');
  void change() => state = const AsyncData(null);
}

class _Network extends NetworkSettingsController {
  @override
  NetworkSettings build() => const NetworkSettings.defaults();
  void change() => state = state.copyWith(syncEnabled: true);
}

class _Authority extends PaymentDestinationStore {
  _Authority(super.ref);
  @override
  bool mayManageNow(String company) => true;
}

void main() {
  Future<(ProviderContainer, _NoDatabase)> setup({
    bool simulatedAuthority = false,
  }) async {
    final db = _NoDatabase();
    final c = ProviderContainer(
      overrides: [
        selectedCompanyProvider.overrideWith(_Selection.new),
        sessionProvider.overrideWith(_Session.new),
        networkSettingsProvider.overrideWith(_Network.new),
        localDatabaseProvider.overrideWith((_) async => db),
        dioProvider.overrideWith(
          (_) => Dio(BaseOptions(baseUrl: 'https://example.invalid/v1')),
        ),
        if (simulatedAuthority)
          paymentDestinationStoreProvider.overrideWith(_Authority.new),
      ],
    );
    addTearDown(c.dispose);
    await c.read(sessionProvider.future);
    await c.read(localDatabaseProvider.future);
    return (c, db);
  }

  test('missing company authority rejects save before IO', () async {
    final (c, db) = await setup();
    await expectLater(
      c.read(storefrontRepositoryProvider).save('A', 0, {}),
      throwsStateError,
    );
    expect(db.attempts, 0);
  });
  for (final revision in [-1, 9007199254740991]) {
    test('invalid revision $revision rejects before IO', () async {
      final (c, db) = await setup(simulatedAuthority: true);
      await expectLater(
        c.read(storefrontRepositoryProvider).save('A', revision, {}),
        throwsStateError,
      );
      expect(db.attempts, 0);
    });
  }
  final changes = <String, void Function(ProviderContainer)>{
    'company': (c) =>
        (c.read(selectedCompanyProvider.notifier) as _Selection).change(),
    'session': (c) => (c.read(sessionProvider.notifier) as _Session).change(),
    'database': (c) => c.invalidate(localDatabaseProvider),
    'network': (c) =>
        (c.read(networkSettingsProvider.notifier) as _Network).change(),
    'client': (c) => c.invalidate(dioProvider),
  };
  for (final change in changes.entries) {
    test('stale ${change.key} rejects before guarded IO', () async {
      final (c, db) = await setup(simulatedAuthority: true);
      final result = c.read(storefrontRepositoryProvider).save('A', 0, {});
      change.value(c);
      await expectLater(result, throwsA(isA<LocalWriteBlocked>()));
      expect(db.attempts, 0);
    });
  }
}
