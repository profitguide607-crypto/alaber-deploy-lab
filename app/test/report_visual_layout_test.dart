import 'package:app/features/catalog/catalog_repository.dart';
import 'package:app/features/reports/financial_report_results.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('trial balance readable debit credit at width $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const Scaffold(
            body: SingleChildScrollView(
              child: FinancialReportResults(
                kind: 'trial-balance',
                currencyCode: 'YER',
                currencyUnit: CurrencyUnit('YER', 0),
                data: {
                  'rows': [
                    {
                      'nameAr': 'حساب الموردين والالتزامات التجارية',
                      'code': '2110',
                      'debitMinor': 3500,
                      'creditMinor': 3500,
                    },
                  ],
                  'totals': {
                    'debitMinor': 3500,
                    'creditMinor': 3500,
                    'balanced': true,
                  },
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('3,500 YER'), findsNWidgets(4));
    });
  }
}
