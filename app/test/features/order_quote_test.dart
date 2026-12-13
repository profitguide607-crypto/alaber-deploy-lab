import 'package:app/features/catalog/catalog_repository.dart';
import 'package:app/features/orders/orders_screen.dart';
import 'package:app/features/cart/commerce_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'order details show the server quote as indicative and separate from order total',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            orderDetailProvider('order-1').overrideWith(
              (ref) async => {
                'order_number': 'AB-101',
                'status': 'confirmed',
                'currency': 'JOD',
                'total_minor': 12500,
                'quoted_currency': 'USD',
                'quoted_total_minor': 1299,
                'quote_rate_numerator': 104,
                'quote_rate_denominator': 100,
                'quote_rate_at': '2026-10-15T12:00:00Z',
                'items': [],
              },
            ),
            currenciesProvider.overrideWith(
              (ref) async => [
                const CurrencyUnit('JOD', 3),
                const CurrencyUnit('USD', 2),
              ],
            ),
          ],
          child: const MaterialApp(
            locale: Locale('en'),
            home: OrderDetailScreen(orderId: 'order-1'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('12.500 JOD'), findsOneWidget);
      expect(find.text('12.99 USD'), findsOneWidget);
      expect(find.text('Conversion rate ratio: 104/100'), findsOneWidget);
      expect(find.textContaining('not proof of payment'), findsOneWidget);
    },
  );
}
