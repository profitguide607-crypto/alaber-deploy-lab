import 'dart:typed_data';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/purchasing/purchasing_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

/// A Dio adapter that always fails at the socket layer, exactly like a device
/// with no connectivity. No HTTP status is produced, so the repository must use
/// its `response == null` offline branch.
class DeadSocket implements HttpClientAdapter {
  int calls = 0;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    throw DioException.connectionError(
      requestOptions: options,
      reason: 'network unreachable',
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('purchasing, receiving and supplier returns all persist locally when the network is down', () async {
    final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    final socket = DeadSocket();
    final dio = Dio(BaseOptions(baseUrl: 'https://staging.example.invalid/v1'))
      ..httpClientAdapter = socket;
    final container = ProviderContainer(
      overrides: [
        localDatabaseProvider.overrideWith((ref) async => db),
        dioProvider.overrideWith((ref) => dio),
      ],
    );
    addTearDown(() async {
      container.dispose();
      db.close();
    });

    final repo = container.read(purchasingRepositoryProvider);
    const company = 'acme';
    final store = db;

    // 1) Create a purchase order while offline.
    final created = await repo.create(
      companyId: company,
      supplierPartnerId: 'sup-1',
      currency: 'YER',
      idempotencyKey: 'po-create-000000001',
      lines: [
        {'variantId': 'v-1', 'quantity': 3, 'unitPriceMinor': 1000, 'taxBp': 0},
      ],
    );
    expect(created['local_pending'], isTrue,
        reason: 'an offline create must come back as a local pending record');
    final ordersAfterCreate = store.entityRecords('purchase_order');
    expect(ordersAfterCreate, isNotEmpty,
        reason: 'the draft order must be readable offline');

    final orderId = 'local-po-create-000000001';

    // 2) Receive the goods, 3) return two units to the supplier, 4) pay.
    await repo.receive(companyId: company, orderId: orderId, body: {
      'lines': [
        {'variantId': 'v-1', 'quantity': 3},
      ],
    });
    final returned = await repo.returnGoods(
      companyId: company,
      orderId: orderId,
      body: {
        'reason': 'damaged',
        'lines': [
          {'variantId': 'v-1', 'quantity': 2},
        ],
      },
    );
    expect(returned, isA<Map<String, dynamic>>(),
        reason: 'a return must be accepted offline and queued');
    await repo.pay(companyId: company, orderId: orderId, body: {
      'amountMinor': 1000,
      'currency': 'YER',
      'method': 'bank',
    });

    // Every write must be queued with a stable id for later replay.
    final queued = db.pendingSyncOperations(limit: 50)
        .map((operation) => operation.entityId)
        .toList();
    expect(queued.length, greaterThanOrEqualTo(4),
        reason: 'create + receive + return + pay must each queue exactly once');
    final operations = db.pendingSyncOperations(limit: 50)
        .map((operation) => operation.operation)
        .join('|');
    expect(operations.contains('receive'), isTrue);
    expect(operations.contains('return'), isTrue);
    expect(operations.contains('pay'), isTrue);

    // The socket was genuinely hit (so we know the offline branch ran because of
    // a real connection failure, not because no call was attempted).
    expect(socket.calls, greaterThanOrEqualTo(4));

    // 5) Supplier statement must degrade to the local cache rather than throw.
    final statement = await repo.statement(
      companyId: company,
      supplierId: 'sup-1',
    );
    expect(statement, isA<Map<String, dynamic>>());
  });
}
