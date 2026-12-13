import 'dart:typed_data';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/account/company_admin_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  late LocalDatabase database;
  late ProviderContainer container;

  setUp(() {
    database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    database.setSyncMetadata('local_session_user_id', 'admin-1');
    LocalEntityStore(database).put(
      type: 'session_user',
      id: 'admin-1',
      payload: {
        'id': 'admin-1',
        'email': 'admin@example.test',
        'is_local_admin': true,
        'companyRoles': const [],
      },
    );
    container = ProviderContainer(
      overrides: [
        localDatabaseProvider.overrideWith((ref) async => database),
      ],
    );
  });

  tearDown(() {
    container.dispose();
    database.close();
  });

  test('creates a real local company with no outbox or seed dataset', () async {
    final company = await container.read(companyAdminRepositoryProvider).create(
          nameAr: 'شركتي',
          nameEn: 'My Company',
          currency: 'JOD',
        );

    expect(company['id'], 'local-admin-company');
    expect(company['local_only'], isTrue);
    expect(company['name_ar'], 'شركتي');
    expect(database.pendingSyncOperations(), isEmpty);
    expect(LocalEntityStore(database).list('company'), hasLength(1));
    expect(LocalEntityStore(database).list('product'), isEmpty);
    final user = LocalEntityStore(database).get('session_user', 'admin-1');
    expect(user?['companyRoles'], isA<List>());
    expect(database.syncMetadata('local_session_user_id'), 'admin-1');
  });

  test('denies company creation to a user without company-management permission', () async {
    LocalEntityStore(database).put(
      type: 'session_user',
      id: 'admin-1',
      payload: {
        'id': 'admin-1',
        'email': 'staff@example.test',
        'is_local_admin': false,
        'companyRoles': const [
          {'companyId': 'c1', 'roles': ['viewer'], 'permissions': ['reports:read']},
        ],
      },
    );

    await expectLater(
      container.read(companyAdminRepositoryProvider).create(
            nameAr: 'ممنوع',
            nameEn: 'Denied',
            currency: 'JOD',
          ),
      throwsA(isA<StateError>()),
    );
    expect(LocalEntityStore(database).list('company'), isEmpty);
  });

  test('a company manager cannot grant themselves owner scope by creating a company', () async {
    LocalEntityStore(database).put(
      type: 'session_user',
      id: 'admin-1',
      payload: {
        'id': 'admin-1',
        'email': 'manager@example.test',
        'is_local_admin': false,
        'companyRoles': const [
          {'companyId': 'c1', 'roles': ['manager'], 'permissions': ['companies:manage']},
        ],
      },
    );

    await expectLater(
      container.read(companyAdminRepositoryProvider).create(
            nameAr: 'ممنوع',
            nameEn: 'Denied',
            currency: 'JOD',
          ),
      throwsA(isA<StateError>()),
    );
    expect(LocalEntityStore(database).list('company'), isEmpty);
  });

  test('cloud mutations use the server contract, normalized payloads, and explicit empty objects', () async {
    final adapter = _RecordingAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'https://example.test'))..httpClientAdapter = adapter;
    final cloudContainer = ProviderContainer(
      overrides: [
        dioProvider.overrideWith((ref) => dio),
        selectedCompanyProvider.overrideWith(_TestSelectedCompanyController.new),
        localDatabaseProvider.overrideWith((ref) async => throw StateError('cloud calls must not read local database')),
      ],
    );
    addTearDown(cloudContainer.dispose);
    final repository = cloudContainer.read(companyAdminRepositoryProvider);

    await repository.grantMembership('company-a', '  USER@Example.Test ');
    await repository.revokeMembership('company-a', 'user-a');
    await repository.assignRole('company-a', 'user-a', 'accountant');
    await repository.removeRole('company-a', 'user-a', 'accountant');

    expect(adapter.requests.map((r) => r.method), ['POST', 'POST', 'POST', 'DELETE']);
    expect(adapter.requests.map((r) => r.path), [
      '/companies/company-a/memberships',
      '/companies/company-a/access/user-a/revoke',
      '/companies/company-a/users/user-a/roles',
      '/companies/company-a/users/user-a/roles/accountant',
    ]);
    expect(adapter.requests[0].data, {'email': 'user@example.test'});
    expect(adapter.requests[1].data, <String, dynamic>{});
    expect(adapter.requests[2].data, {'roleCode': 'accountant'});
    expect(adapter.requests[3].data, <String, dynamic>{});
  });

  test('cloud mutation inputs are validated before any network request', () async {
    final adapter = _RecordingAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'https://example.test'))..httpClientAdapter = adapter;
    final cloudContainer = ProviderContainer(overrides: [
      dioProvider.overrideWith((ref) => dio),
      selectedCompanyProvider.overrideWith(_TestSelectedCompanyController.new),
      localDatabaseProvider.overrideWith((ref) async => throw StateError('cloud calls must not read local database')),
    ]);
    addTearDown(cloudContainer.dispose);
    final repository = cloudContainer.read(companyAdminRepositoryProvider);

    await expectLater(repository.grantMembership('company-a', 'not-an-email'), throwsA(isA<ArgumentError>()));
    await expectLater(repository.revokeMembership('', 'user-a'), throwsA(isA<ArgumentError>()));
    await expectLater(repository.revokeMembership('company-a', ' '), throwsA(isA<ArgumentError>()));
    await expectLater(repository.assignRole('company-a', 'user-a', 'admin'), throwsA(isA<ArgumentError>()));
    await expectLater(repository.removeRole('company-a', 'user-a', 'unexpected-role'), throwsA(isA<ArgumentError>()));
    expect(adapter.requests, isEmpty);
  });
}

class _TestSelectedCompanyController extends SelectedCompanyController {
  @override
  String? build() => 'company-a';

  @override
  void select(String? id) {}
}

class _RecordingAdapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    return ResponseBody.fromString('{}', 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}
