import 'package:app/core/theme/app_theme.dart';
import 'package:app/features/orders/customer_receipt_payment_state.dart';
import 'package:app/features/cart/checkout_delivery_picker.dart';
import 'package:app/features/cart/delivery_policy.dart';
import 'package:app/features/payments/transfer_arrival_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Isolated presentation checks only; no database, financial objects or writes.
CustomerReceiptPaymentState state({
  int paid = 0,
  int? balance,
  bool credit = false,
}) => CustomerReceiptPaymentState.fromSnapshot({
  'total_minor': 100,
  'paid_minor': paid,
  'balance_minor': ?balance,
}, creditApproved: credit);
Widget app(Widget child) => MaterialApp(
  theme: AppTheme.light,
  home: Scaffold(body: child),
);
void main() {
  test('unpaid cash is not credit and cannot use undertaking', () {
    expect(state().requiresUndertaking, false);
    expect(state().canConfirm, false);
  });
  test(
    'approved credit alone can display undertaking for actual outstanding',
    () {
      expect(state(credit: true, paid: 30).requiresUndertaking, true);
      expect(state(credit: true, paid: 30).mode, 'credit');
    },
  );
  test('settled cash and settled credit both omit undertaking', () {
    expect(state(paid: 100).paid, true);
    expect(state(paid: 100, credit: true).requiresUndertaking, false);
  });
  test('status flags cannot turn a zero-paid invoice into paid', () {
    final s = CustomerReceiptPaymentState.fromSnapshot({
      'total_minor': 100,
      'paid_minor': 0,
      'balance_minor': 0,
      'payment_status': 'paid',
    }, creditApproved: false);
    expect(s.valid, false);
    expect(s.canConfirm, false);
  });
  test('credit entitlement must be explicit', () {
    expect(
      CustomerReceiptPaymentState.approvedCredit({
        'kind': 'cash',
        'credit_status': 'approved',
      }),
      false,
    );
    expect(
      CustomerReceiptPaymentState.approvedCredit({'kind': 'credit'}),
      false,
    );
    expect(
      CustomerReceiptPaymentState.approvedCredit({
        'kind': 'credit',
        'credit_status': 'approved',
      }),
      true,
    );
  });
  test('return-adjusted balance must reconcile, not be invented', () {
    final s = CustomerReceiptPaymentState.fromSnapshot({
      'total_minor': 100,
      'paid_minor': 30,
      'returned_minor': 20,
      'balance_minor': 50,
    }, creditApproved: true);
    expect(s.balance, 50);
    expect(s.requiresUndertaking, true);
  });
  testWidgets('delivery categories are collapsed until the dropdown opens', (
    tester,
  ) async {
    String? selected;
    await tester.pumpWidget(
      app(
        CheckoutDeliveryPicker(
          tiers: const [
            DeliveryTier(
              id: 'one',
              label: 'First area',
              maxKm: 0,
              feeMinor: 10,
            ),
            DeliveryTier(
              id: 'two',
              label: 'Second area',
              maxKm: 0,
              feeMinor: 20,
            ),
          ],
          selected: null,
          enabled: true,
          formatFee: (v) => '$v USD',
          onChanged: (v) => selected = v,
        ),
      ),
    );
    expect(find.byType(ChoiceChip), findsNothing);
    expect(selected, isNull);
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Second area · 20 USD').last);
    await tester.pumpAndSettle();
    expect(selected, 'two');
  });
  testWidgets('stale delivery category never becomes zero-fee default', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(
        CheckoutDeliveryPicker(
          tiers: const [
            DeliveryTier(
              id: 'one',
              label: 'First area',
              maxKm: 0,
              feeMinor: 10,
            ),
          ],
          selected: 'removed',
          enabled: true,
          formatFee: (v) => '$v USD',
          onChanged: (_) {},
        ),
      ),
    );
    final state = tester.state<FormFieldState<String>>(
      find.byType(DropdownButtonFormField<String>),
    );
    expect(state.value, isNull);
  });
  testWidgets(
    'arrival approval requires receiving reference AND reviewer attestation',
    (tester) async {
      await tester.pumpWidget(
        app(const TransferArrivalDialog(destination: '1110 · Company bank')),
      );
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      await tester.enterText(find.byType(TextField), 'COMPANY-STATEMENT-REF');
      await tester.pump();
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNotNull,
      );
      // No confirmation click and no funds are claimed; presentation test only.
    },
  );
}
