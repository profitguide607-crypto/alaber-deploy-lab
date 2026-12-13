import 'dart:convert';

import 'package:app/core/widgets/guided_text_field.dart';
import 'package:app/core/widgets/image_reference_field.dart';
import 'package:app/features/payments/payment_destination_projection.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Isolated presentation fixtures, never saved to a company/SQLite/outbox.
final png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=',
);
String get image => 'data:image/png;base64,${base64Encode(png)}';
Widget host(Widget child) => MaterialApp(
  home: Scaffold(body: SingleChildScrollView(child: child)),
);
Map<String, dynamic> method(String type) => {
  'company_id': 'isolated-fixture',
  'destination_id': type,
  'amount_minor': 0,
  'status': 'not_a_payment',
};
void main() {
  test('device image accepted only for local destination', () {
    expect(validateImageReference(image, allowLocal: true), isNull);
    expect(validateImageReference(image, allowLocal: false), isNotNull);
  });
  test('manual HTTPS remains supported', () {
    expect(
      validateImageReference(
        'https://example.invalid/icon.png',
        allowLocal: false,
      ),
      isNull,
    );
  });
  test('unsupported schemes and URL credentials rejected', () {
    for (final value in [
      'file:///tmp/a',
      'javascript:alert(1)',
      'http://example.invalid/a',
      'https://user:secret@example.invalid/a',
    ]) {
      expect(validateImageReference(value, allowLocal: true), isNotNull);
    }
  });
  test('invalid image signature and huge draft fail closed', () {
    expect(
      validateImageReference('data:image/png;base64,AAAA', allowLocal: true),
      isNotNull,
    );
    expect(
      validateImageReference(
        'data:image/png;base64,${'A' * 5600000}',
        allowLocal: true,
      ),
      isNotNull,
    );
  });
  for (final type in ['bank', 'wallet']) {
    test(
      '$type display changes follow stable destination id without collection',
      () {
        final m = method(type);
        final account = <String, dynamic>{
          'id': type,
          '_company': 'isolated-fixture',
          if (type == 'bank') 'bank_name': 'بنك رقم 1',
          if (type == 'wallet') 'provider_name': 'محفظة رقم 1',
          'account_last4': '0001',
          'ledger_account_id': 'private-ledger',
          'balance_minor': 123,
          'secret': 'not_public',
        };
        final first = PaymentDestinationProjection.display(m, account);
        final changed = PaymentDestinationProjection.display(m, {
          ...account,
          'iconUrl': image,
          'appUrl': 'approved-wallet://open',
        });
        expect(
          first['destination_name'],
          type == 'bank' ? 'بنك رقم 1' : 'محفظة رقم 1',
        );
        expect(changed['icon_url'], image);
        expect(changed.containsKey('ledger_account_id'), false);
        expect(changed.containsKey('balance_minor'), false);
        expect(changed.containsKey('secret'), false);
        expect(m['status'], 'not_a_payment');
        expect(m['destination_id'], type);
      },
    );
  }
  test('projection excludes different company or destination', () {
    expect(
      PaymentDestinationProjection.display(method('bank'), {
        'id': 'bank',
        '_company': 'other',
      }),
      isEmpty,
    );
    expect(
      PaymentDestinationProjection.display(method('bank'), {
        'id': 'other',
        '_company': 'isolated-fixture',
      }),
      isEmpty,
    );
    expect(PaymentDestinationProjection.display(method('bank'), null), isEmpty);
  });
  testWidgets('placeholder remains available on focus and hides on input', (
    tester,
  ) async {
    final controller = TextEditingController();
    await tester.pumpWidget(
      host(
        GuidedTextField(
          controller: controller,
          label: 'اسم',
          hint: 'أدخل الاسم',
        ),
      ),
    );
    await tester.tap(find.byType(TextFormField));
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byType(TextField)).decoration?.hintText,
      'أدخل الاسم',
    );
    await tester.enterText(find.byType(TextFormField), 'اسم جديد');
    await tester.pump();
    expect(controller.text, 'اسم جديد');
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });
  testWidgets(
    'pick preview replace and manual link leave no hidden image data field',
    (tester) async {
      final controller = TextEditingController();
      await tester.pumpWidget(
        host(
          ImageReferenceField(
            controller: controller,
            allowLocal: true,
            selectFile: () async =>
                XFile.fromData(png, name: 'icon.png', mimeType: 'image/png'),
          ),
        ),
      );
      await tester.tap(find.text('اختيار الأيقونة'));
      await tester.pumpAndSettle();
      expect(controller.text, image);
      expect(find.byType(Image), findsOneWidget);
      expect(find.text('صورة مختارة من الجهاز'), findsOneWidget);
      expect(find.text(image), findsNothing);
      await tester.tap(find.text('تغيير أو إزالة'));
      await tester.pumpAndSettle();
      expect(controller.text, isEmpty);
      await tester.enterText(
        find.byType(TextFormField),
        'https://example.invalid/new.png',
      );
      expect(controller.text, 'https://example.invalid/new.png');
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    },
  );
  testWidgets('cancel file selection preserves current value', (tester) async {
    final controller = TextEditingController();
    await tester.pumpWidget(
      host(
        ImageReferenceField(
          controller: controller,
          allowLocal: true,
          selectFile: () async => null,
        ),
      ),
    );
    await tester.tap(find.text('اختيار الأيقونة'));
    await tester.pumpAndSettle();
    expect(controller.text, isEmpty);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });
  testWidgets('cloud picker disabled without approved upload contract', (
    tester,
  ) async {
    final controller = TextEditingController();
    var called = false;
    await tester.pumpWidget(
      host(
        ImageReferenceField(
          controller: controller,
          allowLocal: false,
          selectFile: () async {
            called = true;
            return null;
          },
        ),
      ),
    );
    expect(
      tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed,
      isNull,
    );
    expect(called, false);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });
  for (final width in [320.0, 390.0, 768.0]) {
    testWidgets('image field fits $width at doubled text', (tester) async {
      tester.view.physicalSize = Size(width, 1500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controller = TextEditingController();
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(width, 1500),
              textScaler: TextScaler.linear(2),
            ),
            child: Scaffold(
              body: SingleChildScrollView(
                child: ImageReferenceField(
                  controller: controller,
                  allowLocal: true,
                ),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    });
  }
}
