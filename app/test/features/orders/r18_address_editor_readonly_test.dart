import 'dart:async';

import 'package:app/features/cart/commerce_repository.dart';
import 'package:app/features/orders/account_address_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

const address = CustomerAddress(
  id: 'presentation-only',
  recipient: 'Display Name',
  city: 'Display City',
  addressLine: 'Display address line',
  phone: '+12025550123',
  countryCode: 'US',
);

void main() {
  Future<void> open(
    WidgetTester tester,
    Future<CustomerAddress> Function(Map<String, String>) callback, {
    bool Function()? current,
    CustomerAddress? existing = address,
    double width = 900,
    Locale locale = const Locale('en'),
  }) async {
    tester.view.physicalSize = Size(width, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        supportedLocales: const [Locale('en'), Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showDialog<bool>(
                context: context,
                barrierDismissible: false,
                builder: (_) => AccountAddressEditor(
                  existing: existing,
                  isCurrent: current ?? () => true,
                  onSave: callback,
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'single submit stays open and cancel/back are blocked while saving',
    (tester) async {
      final done = Completer<CustomerAddress>();
      var calls = 0;
      await open(tester, (_) {
        calls++;
        return done.future;
      });
      final save = find.widgetWithText(FilledButton, 'Save');
      await tester.tap(save);
      await tester.tap(save);
      await tester.pump();
      expect(calls, 1);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Cancel'))
            .onPressed,
        isNull,
      );
      final context = tester.element(find.byType(AccountAddressEditor));
      final popped = await Navigator.of(context).maybePop();
      expect(popped, isTrue); // pop request consumed by PopScope, route stays.
      await tester.pump();
      expect(find.byType(AlertDialog), findsOneWidget);
      done.complete(address);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(
        find.text('Address saved locally on this device.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('Arabic cancellation closes a clean editor without saving', (
    tester,
  ) async {
    var calls = 0;
    await open(tester, (_) async {
      calls++;
      return address;
    }, locale: const Locale('ar'));
    expect(find.widgetWithText(FilledButton, 'حفظ'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'إلغاء'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(calls, 0);
  });

  testWidgets('pending address cannot be described as server confirmed', (
    tester,
  ) async {
    await open(
      tester,
      (_) async => const CustomerAddress(
        id: 'ui',
        recipient: 'Display',
        city: 'City',
        addressLine: 'Address line',
        phone: '12345678',
        countryCode: 'XX',
        isPending: true,
      ),
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Address saved locally, pending sync; not server confirmation.',
      ),
      findsOneWidget,
    );
  });
  testWidgets('failure retains input and forbids a new create attempt', (
    tester,
  ) async {
    var calls = 0;
    await open(tester, (_) async {
      calls++;
      throw StateError('sensitive-detail');
    });
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(
      find.textContaining('Save completion is unverified.'),
      findsOneWidget,
    );
    expect(find.textContaining('sensitive-detail'), findsNothing);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    expect(
      find.byWidgetPredicate(
        (w) => w is TextField && w.controller?.text == 'Display Name',
      ),
      findsOneWidget,
    );
    expect(calls, 1);
  });
  testWidgets(
    'changed context before save cannot invoke the repository callback',
    (tester) async {
      var calls = 0;
      await open(tester, (_) async {
        calls++;
        return address;
      }, current: () => false);
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pump();
      expect(calls, 0);
      expect(
        find.textContaining('Session or company changed.'),
        findsOneWidget,
      );
    },
  );
  testWidgets(
    'changed context after submit cannot attribute success to new actor',
    (tester) async {
      var current = true;
      final done = Completer<CustomerAddress>();
      await open(tester, (_) => done.future, current: () => current);
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pump();
      current = false;
      done.complete(address);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(
        find.textContaining('Context changed after save began.'),
        findsOneWidget,
      );
      expect(find.text('Address saved locally on this device.'), findsNothing);
    },
  );
  testWidgets(
    'new address has no fabricated country and invalid form never submits',
    (tester) async {
      var calls = 0;
      await open(tester, (_) async {
        calls++;
        return address;
      }, existing: null);
      final field = find.descendant(
        of: find.byKey(const ValueKey('address-countryCode')),
        matching: find.byType(TextField),
      );
      expect(tester.widget<TextField>(field).controller!.text, '');
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pump();
      expect(calls, 0);
      expect(find.byType(AlertDialog), findsOneWidget);
    },
  );
  testWidgets('unsaved edit requires explicit discard before closing', (
    tester,
  ) async {
    await open(tester, (_) async => address);
    await tester.enterText(
      find.byKey(const ValueKey('address-city')),
      'Changed',
    );
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Unsaved changes'), findsOneWidget);
    await tester.tap(find.text('Stay'));
    await tester.pumpAndSettle();
    expect(find.byType(AccountAddressEditor), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    expect(find.byType(AccountAddressEditor), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'narrow dialog fits and is dismissible without writing clean input',
    (tester) async {
      var calls = 0;
      await open(tester, (_) async {
        calls++;
        return address;
      }, width: 375);
      expect(tester.takeException(), isNull);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(calls, 0);
      expect(find.byType(AccountAddressEditor), findsNothing);
    },
  );
}
