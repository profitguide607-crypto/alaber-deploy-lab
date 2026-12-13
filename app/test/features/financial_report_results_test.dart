import 'package:app/features/catalog/catalog_repository.dart';
import 'package:app/features/reports/financial_report_results.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'renders bilingual report data with minor units and FX metadata',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          home: Scaffold(
            body: FinancialReportResults(
              kind: 'profit-and-loss',
              currencyCode: 'SAR',
              currencyUnit: const CurrencyUnit('SAR', 2),
              data: {
                'rows': [
                  {
                    'code': '4000',
                    'nameAr': 'المبيعات',
                    'nameEn': 'Sales',
                    'amountMinor': 12345,
                  },
                ],
                'totals': {'revenueMinor': 12345, 'balanced': true},
                'companies': [
                  {'companyCode': 'AB', 'functionalCurrency': 'SAR'},
                ],
                'translationBasis': 'transaction_timestamp',
                'exchangeRates': [
                  {
                    'companyId': 'co-1',
                    'currency': 'SAR',
                    'numerator': 1,
                    'denominator': 1,
                    'effectiveAt': '2026-01-01',
                  },
                ],
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('123.45 SAR'), findsNWidgets(2));
      expect(find.text('Sales · 4000'), findsOneWidget);
      expect(find.text('AB: SAR'), findsOneWidget);
      expect(
        find.text('Translation timing basis: Transaction-date rate'),
        findsOneWidget,
      );
      expect(find.textContaining('2026-01-01'), findsOneWidget);
    },
  );
}
