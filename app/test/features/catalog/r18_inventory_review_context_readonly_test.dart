import 'package:app/core/database/local_database.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/features/catalog/inventory_admin_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// Sentinel object only: no database constructor, SQLite/file or successful IO.
class _NoDatabase implements LocalDatabase {
  int attempts = 0;
  @override
  dynamic noSuchMethod(Invocation invocation) {
    attempts++;
    throw StateError('database_io_prohibited');
  }
}

class _Selection extends SelectedCompanyController {
  @override
  String? build() => 'A';
  void change() => state = 'B';
}

class _Session extends SessionController {
  @override
  Future<SessionUser?> build() async => const SessionUser(
    id: 'viewer',
    email: 'viewer@example.invalid',
    companyRoles: {
      'A': CompanyRoleScope(permissions: ['inventory:write']),
    },
  );
  void replace() => state = const AsyncData(null);
}

class _Denied extends SessionController {
  @override
  Future<SessionUser?> build() async =>
      const SessionUser(id: 'viewer', email: 'viewer@example.invalid');
}

void main() {
  final commands = <String, Future<Object?> Function(ProviderContainer)>{
    'snapshot': (c) => c
        .read(inventoryAdminRepositoryProvider)
        .reviewInventoryAttempts('A', 'W'),
  };
  Future<(ProviderContainer, _NoDatabase)> setup({bool allowed = true}) async {
    final db = _NoDatabase();
    final c = ProviderContainer(
      overrides: [
        selectedCompanyProvider.overrideWith(_Selection.new),
        sessionProvider.overrideWith(allowed ? _Session.new : _Denied.new),
        localDatabaseProvider.overrideWith((_) async => db),
        dioProvider.overrideWith(
          (_) => Dio(BaseOptions(baseUrl: 'https://example.invalid/v1')),
        ),
      ],
    );
    addTearDown(c.dispose);
    await c.read(sessionProvider.future);
    await c.read(localDatabaseProvider.future);
    return (c, db);
  }

  for (final entry in commands.entries) {
    test(
      '${entry.key} missing existing permission rejects before IO',
      () async {
        final (c, db) = await setup(allowed: false);
        await expectLater(entry.value(c), throwsStateError);
        expect(db.attempts, 0);
      },
    );
    final changes = <String, void Function(ProviderContainer)>{
      'company': (c) =>
          (c.read(selectedCompanyProvider.notifier) as _Selection).change(),
      'session': (c) =>
          (c.read(sessionProvider.notifier) as _Session).replace(),
      'database': (c) => c.invalidate(localDatabaseProvider),
    };
    for (final change in changes.entries) {
      test(
        '${entry.key} stale ${change.key} cannot inspect or publish',
        () async {
          final (c, db) = await setup();
          final result = entry.value(c);
          change.value(c);
          await expectLater(result, throwsA(isA<LocalWriteBlocked>()));
          expect(db.attempts, 0);
        },
      );
    }
  }
}
