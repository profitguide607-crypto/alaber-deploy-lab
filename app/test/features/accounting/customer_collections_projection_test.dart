import 'dart:io';
import 'dart:typed_data';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/offline_repository_support.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/accounting/customer_collections_repository.dart';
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

class _ReceiptAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    '{"receipt_number":"R-1","amount_minor":3000}',
    201,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );

  @override
  void close({bool force = false}) {}
}

void _seedInvoice(OfflineRepositorySupport local) {
  local.store.put(
    type: 'open_invoice',
    id: 'co-1:invoice-1',
    payload: {
      'id': 'invoice-1',
      'invoice_number': 'INV-1',
      'order_number': 'ORD-1',
      'customer_name': 'Customer',
      'currency': 'JOD',
      'total_minor': 10000,
      'paid_minor': 2500,
      'outstanding_minor': 7500,
      'status': 'partially_paid',
      '_company': 'co-1',
    },
  );
}

ProviderContainer _container(LocalDatabase database, Dio dio) =>
    ProviderContainer(
      overrides: [
        dioProvider.overrideWithValue(dio),
        localDatabaseProvider.overrideWith((ref) async => database),
      ],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('offline receipt remains queued and does not alter confirmed invoice totals', () async {
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    final local = OfflineRepositorySupport(database);
    _seedInvoice(local);
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
      ..httpClientAdapter = _OfflineAdapter();
    final container = _container(database, dio);
    addTearDown(() {
      container.dispose();
      database.close();
    });

    final result = await container
        .read(customerCollectionsRepositoryProvider)
        .recordReceipt(
          companyId: 'co-1',
          invoiceId: 'invoice-1',
          amountMinor: 3000,
          method: 'cash',
          idempotencyKey: 'receipt-test-offline-1',
        );

    final invoice = local.store.get('open_invoice', 'co-1:invoice-1')!;
    expect(result['local_pending'], isTrue);
    expect(result['receipt_recorded'], isFalse);
    expect(invoice['paid_minor'], 2500);
    expect(invoice['outstanding_minor'], 7500);
    expect(invoice['status'], 'partially_paid');
    expect(invoice['local_pending_receipt'], isTrue);
    expect(invoice['local_receipt_status'], 'pending');
  });

  test('online receipt updates the local invoice projection only after server acceptance', () async {
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    final local = OfflineRepositorySupport(database);
    _seedInvoice(local);
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
      ..httpClientAdapter = _ReceiptAdapter();
    final container = _container(database, dio);
    addTearDown(() {
      container.dispose();
      database.close();
    });

    final result = await container
        .read(customerCollectionsRepositoryProvider)
        .recordReceipt(
          companyId: 'co-1',
          invoiceId: 'invoice-1',
          amountMinor: 3000,
          method: 'cash',
          idempotencyKey: 'receipt-test-online-1',
        );

    final invoice = local.store.get('open_invoice', 'co-1:invoice-1')!;
    expect(result['receipt_recorded'], isTrue);
    expect(result['local_pending'], isFalse);
    expect(invoice['paid_minor'], 5500);
    expect(invoice['outstanding_minor'], 4500);
    expect(invoice['status'], 'partially_paid');
    expect(invoice['local_pending_receipt'], isFalse);
    expect(invoice['local_receipt_status'], 'confirmed');
  });
}
