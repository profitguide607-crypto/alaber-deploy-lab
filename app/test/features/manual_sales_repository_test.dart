import 'dart:convert';
import 'dart:typed_data';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/core/sync/dio_sync_transport.dart';
import 'package:app/core/sync/sync_engine.dart';
import 'package:app/features/accounting/manual_sales_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

class _ManualInvoiceAdapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  final requestBodies = <Object?>[];
  bool offline = true;
  int? rejectedStatus;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (requestStream == null) {
      requestBodies.add(options.data);
    } else {
      final bytes = <int>[];
      await for (final chunk in requestStream) {
        bytes.addAll(chunk);
      }
      requestBodies.add(
        bytes.isEmpty ? options.data : jsonDecode(utf8.decode(bytes)),
      );
    }
    if (offline) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      );
    }
    if (rejectedStatus != null) {
      return ResponseBody.fromString(
        jsonEncode({'message': 'not_authorized'}),
        rejectedStatus!,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    if (options.uri.path.endsWith('/manual-sales/options')) {
      return ResponseBody.fromString(
        jsonEncode({
          'warehouses': [
            {'id': 'warehouse-1', 'code': 'MAIN', 'name_ar': 'المخزن الرئيسي'},
          ],
          'variants': [
            {
              'variant_id': 'variant-1',
              'variant_sku': 'SKU-1',
              'product_name_ar': 'صنف اختبار',
              'unit_price_minor': 1250,
              'currency': 'JOD',
            },
          ],
        }),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    if (options.uri.path.endsWith('/invoice-report')) {
      return ResponseBody.fromString(
        jsonEncode([
          {
            'id': 'invoice-cash',
            'invoice_number': 'SI-CASH-1',
            'issued_at': '2026-10-10T09:00:00.000Z',
            'variant_ids': 'variant-1',
            'customer_id': 'customer-1',
            'customer_name': 'ليلى',
            'payment_method': 'cash',
            'source_type': 'manual_admin',
            'total_minor': 2500,
            'currency': 'JOD',
          },
          {
            'id': 'invoice-credit',
            'invoice_number': 'SI-CREDIT-1',
            'issued_at': '2026-10-15T09:00:00.000Z',
            'variant_ids': 'variant-2',
            'customer_id': 'customer-2',
            'customer_name': 'سليم',
            'payment_method': 'credit',
            'source_type': 'manual_admin',
            'total_minor': 4100,
            'currency': 'JOD',
          },
        ]),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    if (options.uri.path.endsWith('/manual-invoices')) {
      return ResponseBody.fromString(
        jsonEncode({
          'id': 'server-invoice-1',
          'invoiceNumber': 'SI-202610-001',
          'status': 'issued',
          'currency': 'JOD',
          'totalMinor': 2500,
          'journalEntryId': 'journal-1',
          'sourceType': 'manual_admin',
          'paymentMethod': 'credit',
          'receiptId': null,
        }),
        201,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    if (options.uri.path.endsWith('/sync/pull')) {
      return ResponseBody.fromString(
        jsonEncode({'cursor': '1', 'entities': []}),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    return ResponseBody.fromString(
      jsonEncode({'message': 'unexpected_endpoint'}),
      404,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _ManualInvoiceAdapter adapter;
  late ProviderContainer container;
  late LocalDatabase database;

  setUp(() {
    adapter = _ManualInvoiceAdapter();
    database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
      ..httpClientAdapter = adapter;
    container = ProviderContainer(
      overrides: [
        dioProvider.overrideWithValue(dio),
        localDatabaseProvider.overrideWith((ref) async => database),
      ],
    );
  });

  tearDown(() {
    container.dispose();
    database.close();
  });

  const key = 'manual-offline-idempotency-001';
  const lines = [
    {'variantId': 'variant-1', 'quantity': 2, 'unitPriceMinor': 1250},
  ];

  test(
    'manual invoice options are cached for offline entry and scoped by company',
    () async {
      adapter.offline = false;
      final repository = container.read(manualSalesRepositoryProvider);
      final online = await repository.options('company-1');
      expect(online['warehouses'], hasLength(1));
      expect((online['variants'] as List).single['unit_price_minor'], 1250);

      adapter.offline = true;
      final offline = await repository.options('company-1');
      expect(offline['_company'], 'company-1');
      expect((offline['warehouses'] as List).single['id'], 'warehouse-1');
      expect(adapter.requests.last.uri.path, endsWith('/manual-sales/options'));
    },
  );

  test('report filters are applied to cached invoices while offline', () async {
    final repository = container.read(manualSalesRepositoryProvider);
    adapter.offline = false;
    expect(await repository.report('company-1'), hasLength(2));

    adapter.offline = true;
    final filtered = await repository.report(
      'company-1',
      query: 'سليم',
      customerId: 'customer-2',
      variantId: 'variant-2',
      from: '2026-10-11',
      to: '2026-10-20',
      paymentMethod: 'credit',
      limit: 1,
    );
    expect(filtered, hasLength(1));
    expect(filtered.single['id'], 'invoice-credit');

    final capped = await repository.report('company-1', limit: 1);
    expect(capped, hasLength(1));
    expect(capped.single['id'], 'invoice-credit');
  });

  test('offline create remains a local pending command and replays through the API', () async {
    final repository = container.read(manualSalesRepositoryProvider);
    final queued = await repository.create(
      companyId: 'company-1',
      warehouseId: 'warehouse-1',
      customerId: 'customer-1',
      paymentMethod: 'credit',
      lines: lines,
      idempotencyKey: key,
    );

    expect(queued['local_pending'], isTrue);
    expect(queued['status'], 'awaiting_sync');
    expect(database.pendingSyncCount(), 1);
    final operation = database.pendingSyncOperations().single;
    expect(operation.entityType, 'manual_sales_invoice');
    expect(operation.operation, 'create');
    expect(operation.id, key);
    expect(jsonDecode(operation.payloadJson)['idempotencyKey'], key);
    expect(await repository.pendingInvoices('company-1'), hasLength(1));

    adapter.offline = false;
    final result = await SyncEngine(
      database,
      DioSyncTransport(
        Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
          ..httpClientAdapter = adapter,
      ),
    ).runOnce();

    expect(result.pushed, 1);
    expect(database.syncMetadata('sync_cursor'), '1');
    expect(result.failed, 0);
    expect(database.pendingSyncCount(), 0);
    final invoicePost = adapter.requests
        .where((request) => request.uri.path.endsWith('/manual-invoices'))
        .last;
    expect(invoicePost.method, 'POST');
    expect(invoicePost.headers['Idempotency-Key'], key);
    expect(adapter.requestBodies[adapter.requests.indexOf(invoicePost)], {
      'warehouseId': 'warehouse-1',
      'customerId': 'customer-1',
      'paymentMethod': 'credit',
      'lines': lines,
    });
    final stored = database.entityRecord(
      'manual_sales_invoice',
      'company-1:$key',
    );
    final storedPayload = jsonDecode(stored!['payload_json'] as String);
    expect(storedPayload['id'], 'server-invoice-1');
    expect(storedPayload['status'], 'issued');
    expect(storedPayload['local_pending'], isFalse);
    expect(await repository.pendingInvoices('company-1'), isEmpty);
  });

  test('online create records the authoritative API invoice and clears its outbox row', () async {
    adapter.offline = false;
    final result = await container
        .read(manualSalesRepositoryProvider)
        .create(
          companyId: 'company-1',
          warehouseId: 'warehouse-1',
          customerId: 'customer-1',
          paymentMethod: 'credit',
          lines: lines,
          idempotencyKey: key,
        );

    expect(result['id'], 'server-invoice-1');
    expect(result['status'], 'issued');
    expect(result['local_pending'], isFalse);
    expect(database.pendingSyncCount(), 0);
    expect(
      adapter.requests.single.uri.path,
      endsWith('/companies/company-1/manual-invoices'),
    );
    expect(adapter.requests.single.headers['Idempotency-Key'], key);
    expect(adapter.requestBodies.single, {
      'warehouseId': 'warehouse-1',
      'customerId': 'customer-1',
      'paymentMethod': 'credit',
      'lines': lines,
    });
  });

  test('permanent API rejection is retained as dead-letter and can be retried explicitly', () async {
    adapter.offline = false;
    adapter.rejectedStatus = 403;
    final repository = container.read(manualSalesRepositoryProvider);
    await expectLater(
      repository.create(
        companyId: 'company-1',
        warehouseId: 'warehouse-1',
        customerId: 'customer-1',
        paymentMethod: 'credit',
        lines: lines,
        idempotencyKey: key,
      ),
      throwsA(isA<DioException>()),
    );

    final queued = await repository.pendingInvoices('company-1');
    expect(queued.single['sync_status'], 'dead_letter');
    expect(database.syncOperation(key)?['status'], 'dead_letter');

    await repository.retryPending(key);
    expect(database.syncOperation(key)?['status'], 'pending');
  });
}
