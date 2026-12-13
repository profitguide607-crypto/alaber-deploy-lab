import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/payments/payment_proofs_repository.dart';

class _PaymentAdapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final response = switch ((options.path, options.method)) {
      ('/companies/acme/payment-methods', _) => '{"retentionConfigured":true,"retentionDays":30,"methods":[{"id":"m1","transfer_type":"bank_transfer","public_label":"Bank","public_instructions":"Transfer first","currency":"JOD"}]}',
      ('/companies/acme/payment-proofs/mine', _) => '[{"id":"p1","invoice_id":"i1","reference":"ref-1","amount_minor":1250,"currency":"JOD","status":"pending","review_reason":null}]',
      ('/companies/acme/payment-proofs', 'GET') => '[{"id":"p1","invoice_id":"i1","customer_id":"u1","reference":"ref-1","amount_minor":1250,"currency":"JOD","status":"pending","public_label":"Bank","submitted_at":"2026-10-24T00:00:00Z"}]',
      ('/companies/acme/payment-proofs', 'POST') => '{"id":"p2","invoiceId":"i2","reference":"ref-2","amountMinor":2500,"currency":"JOD","status":"pending"}',
      _ => '{}',
    };
    return ResponseBody.fromString(
      response,
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late Dio dio;
  late _PaymentAdapter adapter;
  late PaymentProofsRepository repository;

  setUp(() {
    adapter = _PaymentAdapter();
    dio = Dio(BaseOptions(baseUrl: 'https://example.test/v1'))
      ..httpClientAdapter = adapter;
    repository = PaymentProofsRepository(dio);
  });

  tearDown(() => dio.close(force: true));

  test(
    'maps public payment methods without exposing private bank account IDs',
    () async {
      final response = await repository.methods('acme');
      expect(response.retentionConfigured, isTrue);
      expect(response.retentionDays, 30);
      expect(response.methods.single.publicLabel, 'Bank');
      expect(response.methods.single.currency, 'JOD');
    },
  );

  test(
    'customer history and review queue use separate scoped endpoints',
    () async {
      final mine = await repository.customerProofs('acme', 'i1');
      final pending = await repository.pendingProofs('acme');
      expect(mine.single.status, 'pending');
      expect(pending.single.customerId, 'u1');
      final historyRequest = adapter.requests.firstWhere(
        (request) => request.queryParameters.containsKey('invoiceId'),
      );
      final queueRequest = adapter.requests.firstWhere(
        (request) => request.queryParameters.containsKey('status'),
      );
      expect(historyRequest.path, '/companies/acme/payment-proofs/mine');
      expect(historyRequest.queryParameters['invoiceId'], 'i1');
      expect(queueRequest.path, '/companies/acme/payment-proofs');
      expect(queueRequest.queryParameters['status'], 'pending');
    },
  );

  test('submission sends only the server-calculated proof fields and trims reference', () async {
    final proof = await repository.submit(
      companyId: 'acme',
      invoiceId: 'i2',
      methodId: 'm2',
      reference: '  ref-2  ',
    );
    final request = adapter.requests.last;
    expect(request.method, 'POST');
    expect(request.data, {
      'invoiceId': 'i2',
      'methodId': 'm2',
      'reference': 'ref-2',
    });
    expect(proof.amountMinor, 2500);
    expect(proof.status, 'pending');
    expect(
      adapter.requests.any((item) => item.path.endsWith('/sync/push')),
      isFalse,
    );
  });

  test(
    'admin review posts an explicit decision and required rejection reason',
    () async {
      await repository.review(
        companyId: 'acme',
        proofId: 'p1',
        decision: 'rejected',
        reason: 'Reference not found',
      );
      expect(
        adapter.requests.last.path,
        '/companies/acme/payment-proofs/p1/review',
      );
      expect(adapter.requests.last.data, {
        'decision': 'rejected',
        'reason': 'Reference not found',
      });
    },
  );
}
