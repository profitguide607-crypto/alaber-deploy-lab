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
  final commands =
      <String, Future<Map<String, dynamic>> Function(CatalogAdminRepository)>{
        'create': (r) => r.createProduct('A', {
          'categoryId': 'cat',
          'sku': 'SKU',
          'slug': 'product',
          'nameAr': 'للعرض',
          'variants': [
            {'sku': 'V', 'name': 'Variant'},
          ],
        }),
        'update': (r) => r.updateProduct('A', 'P', {'nameAr': 'للعرض'}),
        'price': (r) => r.setPrice('A', 'V', 100),
        'publish': (r) => r.publish('A', 'P'),
      };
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
        dioProvider.overrideWith(
          (_) => Dio(BaseOptions(baseUrl: 'https://example.invalid/v1')),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container.read(sessionProvider.future);
    await container.read(localDatabaseProvider.future);
    await Future<void>.delayed(Duration.zero);
    return (container, db);
  }

  for (final entry in commands.entries) {
    test('${entry.key} missing authority aborts without IO', () async {
      final (c, db) = await setup(allowed: false);
      await expectLater(
        entry.value(c.read(catalogAdminRepositoryProvider)),
        throwsStateError,
      );
      expect(db.ioAttempts, 0);
    });
    final replacements = <String, void Function(ProviderContainer)>{
      'company': (c) =>
          (c.read(selectedCompanyProvider.notifier) as _Selection).change(),
      'actor': (c) => (c.read(sessionProvider.notifier) as _Session).replace(),
      'network': (c) {
        c.invalidate(networkSettingsProvider);
        c.read(networkSettingsProvider);
      },
      'endpoint': (c) {
        c.read(dioProvider).options.baseUrl = 'https://other.invalid/v1';
      },
      'client': (c) {
        c.invalidate(dioProvider);
        c.read(dioProvider);
      },
      'database': (c) {
        c.invalidate(localDatabaseProvider);
      },
    };
    for (final replacement in replacements.entries) {
      test(
        '${entry.key} ${replacement.key} replacement before guarded work aborts without IO',
        () async {
          final (c, db) = await setup();
          final result = entry.value(c.read(catalogAdminRepositoryProvider));
          replacement.value(c);
          await expectLater(result, throwsA(isA<LocalWriteBlocked>()));
          expect(db.ioAttempts, 0);
        },
      );
    }
  }
}
