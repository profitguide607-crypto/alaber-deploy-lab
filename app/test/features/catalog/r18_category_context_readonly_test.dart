import 'package:app/core/database/local_database.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/features/catalog/catalog_admin_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// Interface sentinel only: no SQLite instance, file, parallel store or transaction.
class _NoDatabase implements LocalDatabase {
  int ioAttempts = 0;
  @override
  dynamic noSuchMethod(Invocation invocation) {
    ioAttempts++;
    throw StateError('database_io_prohibited');
  }
}

class _Selection extends SelectedCompanyController {
  @override
  String? build() => 'A';
  void change() => state = 'B';
}

class _Network extends NetworkSettingsController {
  @override
  NetworkSettings build() => const NetworkSettings.defaults().copyWith();
}

class _Session extends SessionController {
  @override
  Future<SessionUser?> build() async => const SessionUser(
    id: 'display-session',
    email: 'ui@example.invalid',
    companyRoles: {
      'A': CompanyRoleScope(permissions: ['catalog:write']),
    },
  );
  void replace() => state = const AsyncData(null);
}

class _DeniedSession extends SessionController {
  @override
  Future<SessionUser?> build() async =>
      const SessionUser(id: 'display-session', email: 'ui@example.invalid');
}

void main() {
  const draft = {'slug': 'display-category', 'nameAr': 'للعرض فقط'};
  Future<(ProviderContainer, _NoDatabase)> setup({bool allowed = true}) async {
    final db = _NoDatabase();
    final container = ProviderContainer(
      overrides: [
        selectedCompanyProvider.overrideWith(_Selection.new),
        networkSettingsProvider.overrideWith(_Network.new),
        sessionProvider.overrideWith(
          allowed ? _Session.new : _DeniedSession.new,
        ),
        localDatabaseProvider.overrideWith((_) async => db),
        dioProvider.overrideWithValue(
          Dio(BaseOptions(baseUrl: 'https://example.invalid/v1')),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container.read(sessionProvider.future);
    await container.read(localDatabaseProvider.future);
    await Future<void>.delayed(Duration.zero);
    expect(container.read(sessionProvider).asData?.value, isNotNull);
    expect(
      identical(container.read(localDatabaseProvider).asData?.value, db),
      isTrue,
    );
    expect(container.read(selectedCompanyProvider), 'A');
    return (container, db);
  }

  test('wrong selected company cannot reach database or network', () async {
    final (c, db) = await setup();
    await expectLater(
      c.read(catalogAdminRepositoryProvider).createCategory('B', draft),
      throwsStateError,
    );
    expect(db.ioAttempts, 0);
  });
  test('missing catalog authority cannot reach database or network', () async {
    final (c, db) = await setup(allowed: false);
    await expectLater(
      c.read(catalogAdminRepositoryProvider).createCategory('A', draft),
      throwsStateError,
    );
    expect(db.ioAttempts, 0);
  });
  test(
    'company switch during initial await cannot install deferred writes',
    () async {
      final (c, db) = await setup();
      final future = c
          .read(catalogAdminRepositoryProvider)
          .createCategory('A', draft);
      (c.read(selectedCompanyProvider.notifier) as _Selection).change();
      await expectLater(future, throwsA(isA<LocalWriteBlocked>()));
      expect(db.ioAttempts, 0);
    },
  );
  test(
    'session replacement during initial await cannot install deferred writes',
    () async {
      final (c, db) = await setup();
      final future = c
          .read(catalogAdminRepositoryProvider)
          .createCategory('A', draft);
      (c.read(sessionProvider.notifier) as _Session).replace();
      await expectLater(future, throwsA(isA<LocalWriteBlocked>()));
      expect(db.ioAttempts, 0);
    },
  );
  test('network object replacement during initial await invalidates pending context', () async {
    final (c, db) = await setup();
    final future = c
        .read(catalogAdminRepositoryProvider)
        .createCategory('A', draft);
    c.invalidate(networkSettingsProvider);
    c.read(networkSettingsProvider);
    await expectLater(future, throwsA(isA<LocalWriteBlocked>()));
    expect(db.ioAttempts, 0);
  });
  test(
    'API base mutation during initial await cannot reach guarded work',
    () async {
      final (c, db) = await setup();
      final future = c
          .read(catalogAdminRepositoryProvider)
          .createCategory('A', draft);
      c.read(dioProvider).options.baseUrl = 'https://other.invalid/v1';
      await expectLater(future, throwsA(isA<LocalWriteBlocked>()));
      expect(db.ioAttempts, 0);
    },
  );
}
