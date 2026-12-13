import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/payments/transfer_arrival_dialog.dart';
import 'package:app/features/payments/payment_rejection_dialog.dart';

void main() {
  Future<void> open(WidgetTester t, Widget dialog, {double width = 900}) async {
    t.view.physicalSize = Size(width, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        builder: (_, child) =>
            Directionality(textDirection: TextDirection.rtl, child: child!),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () =>
                  showDialog<Object?>(context: context, builder: (_) => dialog),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
  }

  testWidgets(
    'reason route owns controller through exit; no financial operation',
    (t) async {
      await open(t, const PaymentRejectionDialog(arabic: true));
      expect(
        t.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      await t.enterText(find.byType(TextField), 'display-only reason');
      await t.pump();
      await t.tap(find.text('تأكيد الرفض'));
      await t.pumpAndSettle();
      expect(find.byType(PaymentRejectionDialog), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'manual arrival requires both checkbox and original reference input',
    (t) async {
      await open(
        t,
        const TransferArrivalDialog(destination: 'display-only ledger'),
      );
      expect(
        t.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      await t.enterText(find.byType(TextField), 'display-only reference');
      await t.pump();
      expect(
        t.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      await t.tap(find.byType(Checkbox));
      await t.pump();
      expect(
        t.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNotNull,
      );
      // Deliberately do not submit any repository command or financial review.
    },
  );
  for (final width in [320.0, 360.0, 480.0]) {
    testWidgets('reason dialog RTL width $width does not overflow', (t) async {
      await open(t, const PaymentRejectionDialog(arabic: true), width: width);
      await t.enterText(find.byType(TextField), 'سبب للعرض فقط');
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  }
}
