import 'dart:io';
import 'dart:typed_data';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/purchasing/purchasing_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

class _OfflineAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    throw DioException(
      requestOptions: options,
      type: DioExceptionType.connectionError,
      error: const SocketException('offline'),
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('offline purchase creation remains visible in the purchase-order list', () async {
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
      ..httpClientAdapter = _OfflineAdapter();
    final container = ProviderContainer(
      overrides: [
        dioProvider.overrideWithValue(dio),
        localDatabaseProvider.overrideWith((ref) async => database),
      ],
    );
    addTearDown(() {
      container.dispose();
      database.close();
    });

    final repository = container.read(purchasingRepositoryProvider);
    await repository.create(
      companyId: 'co-1',
      supplierPartnerId: 'supplier-7',
      currency: 'JOD',
      idempotencyKey: 'purchase-test-1',
      lines: [
        {'variantId': 'variant-1', 'quantity': 2},
      ],
    );

    final orders = await repository.orders('co-1');
    expect(orders, hasLength(1));
    expect(orders.single['status'], 'pending_sync');
    expect(orders.single['supplier_name'], 'supplier-7');
    expect(orders.single['local_pending'], isTrue);
  });

  test('purchase approval stays online-only and is not queued while offline', () async {
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
      ..httpClientAdapter = _OfflineAdapter();
    final container = ProviderContainer(
      overrides: [
        dioProvider.overrideWithValue(dio),
        localDatabaseProvider.overrideWith((ref) async => database),
      ],
    );
    addTearDown(() {
      container.dispose();
      database.close();
    });

    await expectLater(
      container.read(purchasingRepositoryProvider).transition(
        companyId: 'co-1',
        orderId: 'order-1',
        action: 'approve',
      ),
      throwsA(isA<PurchaseApprovalOfflineException>()),
    );
    expect(LocalEntityStore(database).list('purchase_operation'), isEmpty);
  });
}
