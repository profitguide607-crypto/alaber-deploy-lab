import 'package:app/features/cart/checkout_payment_fields.dart';
import 'package:app/features/cart/checkout_delivery_picker.dart';
import 'package:app/features/cart/delivery_policy.dart';
import 'package:app/features/payments/payment_proofs_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// Public-response fixtures only. No repository writes, orders, receipts or DB.
void main() {
  for (final kind in ['bank', 'wallet']) {
    testWidgets('$kind checkout reflects response update with same method id', (
      tester,
    ) async {
      final reference = TextEditingController();
      final label = kind == 'bank' ? 'بنك رقم 1' : 'محفظة رقم 1';
      var suffix = '';
      final container = ProviderContainer(
        overrides: [
          paymentMethodsProvider('isolated-fixture').overrideWith(
            (ref) async => PaymentMethodsResponse(
              retentionConfigured: false,
              retentionDays: null,
              methods: [
                PaymentMethodOption(
                  id: 'stable-id',
                  transferType:
                      '${kind == 'bank' ? 'bank' : 'wallet'}_transfer',
                  publicLabel: '$label$suffix',
                  publicInstructions: 'بيانات اختبار معزولة$suffix',
                  currency: 'YER',
                  destinationName: '$label$suffix',
                ),
              ],
            ),
          ),
        ],
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: CheckoutPaymentFields(
                  companyId: 'isolated-fixture',
                  currency: 'YER',
                  kind: kind,
                  methodId: 'stable-id',
                  reference: reference,
                  onMethodChanged: (_) {},
                  enabled: true,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('جهة حساب الشركة المستفيد: $label'), findsOneWidget);
      suffix = ' — معدّل';
      container.invalidate(paymentMethodsProvider('isolated-fixture'));
      await tester.pumpAndSettle();
      expect(
        find.text('جهة حساب الشركة المستفيد: $label$suffix'),
        findsOneWidget,
      );
      expect(find.text('بيانات اختبار معزولة$suffix'), findsOneWidget);
      expect(reference.text, isEmpty);
      await tester.pumpWidget(const SizedBox());
      container.dispose();
      reference.dispose();
    });
  }
  testWidgets(
    'shipping dropdown follows renamed fees and removes archived selection',
    (tester) async {
      var tiers = const [
        DeliveryTier(
          id: 'stable-tier',
          label: 'توصيل اختبار معزول',
          feeMinor: 5,
          maxKm: 0,
        ),
      ];
      Widget view() => MaterialApp(
        home: Scaffold(
          body: CheckoutDeliveryPicker(
            tiers: tiers,
            selected: 'stable-tier',
            enabled: true,
            formatFee: (v) => '$v YER',
            onChanged: (_) {},
          ),
        ),
      );
      await tester.pumpWidget(view());
      expect(find.text('توصيل اختبار معزول · 5 YER'), findsOneWidget);
      tiers = const [
        DeliveryTier(
          id: 'stable-tier',
          label: 'اسم معدّل',
          feeMinor: 7,
          maxKm: 0,
        ),
      ];
      await tester.pumpWidget(view());
      expect(find.text('اسم معدّل · 7 YER'), findsOneWidget);
      tiers = [];
      await tester.pumpWidget(view());
      final dropdown = tester.widget<DropdownButtonFormField<String>>(
        find.byType(DropdownButtonFormField<String>),
      );
      expect(dropdown.initialValue, isNull);
      expect(dropdown.onChanged, isNull);
      expect(tester.takeException(), isNull);
    },
  );
}
