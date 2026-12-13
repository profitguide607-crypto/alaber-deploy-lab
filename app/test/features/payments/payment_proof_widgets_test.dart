import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/catalog/catalog_repository.dart';
import 'package:app/features/payments/customer_payment_proof_section.dart';
import 'package:app/features/payments/payment_proof_review_panel.dart';

class _WidgetPaymentAdapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final body = switch ((options.path, options.method)) {
      ('/companies/acme/payment-methods', _) => {
        'retentionConfigured': true,
        'retentionDays': 30,
        'methods': [
          {
            'id': 'method-1',
            'transfer_type': 'bank_transfer',
            'public_label': 'تحويل بنكي',
            'public_instructions': 'حوّل إلى حساب الشركة',
            'currency': 'JOD',
          },
        ],
      },
      ('/companies/acme/payment-proofs/mine', _) => <dynamic>[],
      ('/companies/acme/payment-proofs', 'GET') => [
        {
          'id': 'proof-1',
          'invoice_id': 'invoice-1',
          'customer_id': 'customer-1',
          'method_id': 'method-1',
          'reference': 'bank-reference-1',
          'amount_minor': 1250,
          'currency': 'JOD',
          'status': 'pending',
          'public_label': 'تحويل بنكي',
          'submitted_at': '2026-10-24T00:00:00Z',
        },
      ],
      ('/companies/acme/payment-proofs', 'POST') => {
        'id': 'proof-2',
        'invoiceId': 'invoice-2',
        'reference': 'customer-ref-1',
        'amountMinor': 2500,
        'currency': 'JOD',
        'status': 'pending',
      },
      _ => <String, dynamic>{},
    };
    final response = jsonEncode(body);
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
  late _WidgetPaymentAdapter adapter;

  setUp(() {
    adapter = _WidgetPaymentAdapter();
    dio = Dio(BaseOptions(baseUrl: 'https://example.test/v1'))
      ..httpClientAdapter = adapter;
  });

  tearDown(() => dio.close(force: true));

  Widget shell(Widget child) => ProviderScope(
    overrides: [
      dioProvider.overrideWithValue(dio),
      currenciesProvider.overrideWith((ref) async => [CurrencyUnit('JOD', 2)]),
    ],
    child: MaterialApp(home: Scaffold(body: child)),
  );

  testWidgets('customer validates reference and submits a pending proof', (
    tester,
  ) async {
    await tester.pumpWidget(
      shell(
        const CustomerPaymentProofSection(
          companyId: 'acme',
          invoiceId: 'invoice-2',
          invoiceStatus: 'issued',
          totalMinor: 2500,
          paidMinor: 0,
          currency: 'JOD',
          onlineAllowed: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('المبلغ المتبقي'), findsOneWidget);
    expect(find.text('حوّل إلى حساب الشركة'), findsOneWidget);
    await tester.tap(find.text('إرسال للمراجعة'));
    await tester.pumpAndSettle();
    expect(find.textContaining('المرجع مطلوب'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField), ' customer-ref-1 ');
    await tester.tap(find.text('إرسال للمراجعة'));
    await tester.pumpAndSettle();
    final post = adapter.requests.firstWhere(
      (request) => request.method == 'POST',
    );
    expect(post.data, {
      'invoiceId': 'invoice-2',
      'methodId': 'method-1',
      'reference': 'customer-ref-1',
    });
    expect(find.textContaining('أُرسل الإثبات للمراجعة'), findsOneWidget);
  });

  testWidgets('customer proof form stays unavailable in offline mode', (
    tester,
  ) async {
    await tester.pumpWidget(
      shell(
        const CustomerPaymentProofSection(
          companyId: 'acme',
          invoiceId: 'invoice-2',
          invoiceStatus: 'issued',
          totalMinor: 2500,
          paidMinor: 0,
          currency: 'JOD',
          onlineAllowed: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.textContaining('متاح عند الاتصال بالإنترنت فقط'),
      findsOneWidget,
    );
    expect(find.byType(TextFormField), findsNothing);
    expect(adapter.requests, isEmpty);
  });

  testWidgets(
    'admin reviews a pending proof only after explicit confirmation',
    (tester) async {
      await tester.pumpWidget(
        shell(const PaymentProofReviewPanel(companyId: 'acme')),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('invoice-1'), findsOneWidget);
      expect(find.textContaining('bank-reference-1'), findsOneWidget);
      await tester.tap(find.text('قبول وتسجيل الإيصال'));
      await tester.pumpAndSettle();
      expect(find.textContaining('تأكدت من وصول التحويل؟'), findsOneWidget);
      expect(
        adapter.requests.where((request) => request.method == 'POST'),
        isEmpty,
      );

      await tester.tap(find.text('اعتماد'));
      await tester.pumpAndSettle();
      expect(
        adapter.requests.any(
          (request) =>
              request.method == 'POST' &&
              request.path.endsWith('/proof-1/review') &&
              (request.data as Map)['decision'] == 'accepted',
        ),
        isTrue,
      );
      expect(
        find.textContaining('اعتُمد الإثبات وسُجل الإيصال'),
        findsOneWidget,
      );
    },
  );
}
