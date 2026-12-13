import 'dart:convert';
import 'dart:typed_data';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/account/company_profile_repository.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

class _ProfileAdapter implements HttpClientAdapter {
  int? statusCode;
  bool offline = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (offline) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      );
    }
    final status = statusCode ?? 200;
    return ResponseBody.fromString(
      jsonEncode(
        status >= 400 ? {'message': 'rejected'} : {'name_ar': 'محدّث'},
      ),
      status,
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

class _Session extends SessionController {
  @override
  Future<SessionUser?> build() async => const SessionUser(
    id: 'manager',
    email: 'manager@example.test',
    companyRoles: {
      'company-1': CompanyRoleScope(permissions: ['companies:manage']),
    },
  );
}

void main() {
  late LocalDatabase database;
  late ProviderContainer container;
  late _ProfileAdapter adapter;

  setUp(() async {
    database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    adapter = _ProfileAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
      ..httpClientAdapter = adapter;
    container = ProviderContainer(
      overrides: [
        dioProvider.overrideWithValue(dio),
        sessionProvider.overrideWith(_Session.new),
        localDatabaseProvider.overrideWith((ref) async => database),
        networkSettingsProvider.overrideWith(_SyncEnabledController.new),
      ],
    );
    await container.read(localDatabaseProvider.future);
    await container.read(sessionProvider.future);
    await container.read(selectedCompanyProvider.notifier).waitUntilLoaded();
  });

  tearDown(() {
    container.dispose();
    database.close();
  });

  for (final pendingType in [null, 'company', 'company_profile']) {
    test(
      'local profile keeps both rows consistent (pending: $pendingType)',
      () async {
        final store = LocalEntityStore(database);
        store.put(
          type: 'company',
          id: 'company-1',
          payload: {
            'id': 'company-1',
            'local_only': true,
            'address_line': 'old',
            'addressLine': 'old',
          },
        );
        store.put(
          type: 'company_profile',
          id: 'company-1',
          payload: {
            'company_id': 'company-1',
            'address_line': 'old',
            'addressLine': 'old',
          },
        );
        store.put(
          type: 'company',
          id: 'company-2',
          payload: {'address_line': 'other'},
        );
        if (pendingType != null) {
          database.enqueueSyncOperation(
            operationId: 'fixture',
            entityType: pendingType,
            entityId: 'company-1',
            operation: 'update',
            payload: {},
            requestHash: 'fixture',
          );
        }
        final repository = container.read(companyProfileRepositoryProvider);
        final update = repository.update('company-1', {'addressLine': 'new'});
        if (pendingType != null) {
          await expectLater(
            update,
            throwsA(
              isA<StateError>().having(
                (e) => e.message,
                'message',
                'company_profile_pending_sync',
              ),
            ),
          );
        } else {
          await update;
        }
        for (final type in ['company', 'company_profile']) {
          final row = store.get(type, 'company-1')!;
          expect(row['address_line'], pendingType == null ? 'new' : 'old');
          expect(row['addressLine'], row['address_line']);
        }
        expect(store.get('company', 'company-2')?['address_line'], 'other');
      },
    );
  }

  test('does not queue a server-rejected company profile edit', () async {
    adapter.statusCode = 403;

    await expectLater(
      container.read(companyProfileRepositoryProvider).update('company-1', {
        'nameAr': 'اسم جديد',
      }),
      throwsA(isA<DioException>()),
    );

    expect(database.pendingSyncOperations(), isEmpty);
    expect(
      LocalEntityStore(database).get('company_profile', 'company-1'),
      isNull,
    );
  });

  test(
    'keeps cloud company profile online-authoritative after connectivity loss',
    () async {
      adapter.offline = true;

      await expectLater(
        container.read(companyProfileRepositoryProvider).update('company-1', {
          'nameAr': 'اسم محفوظ دون اتصال',
        }),
        throwsA(isA<StateError>()),
      );
      expect(database.pendingSyncOperations(), isEmpty);
      expect(
        LocalEntityStore(database).get('company_profile', 'company-1'),
        isNull,
      );
    },
  );
}
