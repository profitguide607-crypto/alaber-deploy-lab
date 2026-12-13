import 'package:app/features/accounting/manual_sales_invoice_browser.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('newManualSalesNumber continues a short digit sequence', () {
    expect(newManualSalesNumber(const []), '1');
    expect(
      newManualSalesNumber(const [
        {'invoice_number': 'MS-1734000000001'},
        {'invoice_number': '7'},
      ]),
      '8',
    );
    expect(
      newManualSalesNumber(const [
        {'invoice_number': 'MS-x'},
      ]),
      '1',
    );
  });

  testWidgets('read-only number browses posted invoices and returns to draft', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ManualSalesInvoiceBrowser(
            draftNumber: 'MS-DRAFT',
            companyId: 'one',
            customers: [],
            posted: [
              {
                'invoice_number': 'MS-1',
                'booked_at': '2026-12-01',
                'total_minor': 100,
                'currency': 'YER',
              },
              {
                'invoice_number': 'MS-2',
                'booked_at': '2026-12-02',
                'total_minor': 100,
                'currency': 'USD',
              },
            ],
          ),
        ),
      ),
    );
    String? number() =>
        tester.widget<EditableText>(find.byType(EditableText)).controller.text;
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).readOnly,
      isTrue,
    );
    expect(number(), 'MS-DRAFT');
    await tester.tap(find.byTooltip('الفاتورة السابقة'));
    await tester.pump();
    expect(number(), 'MS-2');
    await tester.tap(find.byTooltip('الفاتورة السابقة'));
    await tester.pump();
    expect(number(), 'MS-1');
    expect(
      tester
          .widget<IconButton>(
            find.byWidgetPredicate(
              (w) => w is IconButton && w.tooltip == 'الفاتورة السابقة',
            ),
          )
          .onPressed,
      isNull,
    );
    await tester.tap(find.byTooltip('الفاتورة التالية'));
    await tester.pump();
    expect(number(), 'MS-2');
    await tester.tap(find.text('العودة إلى المسودة'));
    await tester.pump();
    expect(number(), 'MS-DRAFT');
    await tester.tap(find.byTooltip('بحث في الفواتير المحلية'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    await tester.enterText(find.byType(TextField), 'MS-1');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    await tester.tap(find.widgetWithText(ListTile, 'MS-1'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    expect(number(), 'MS-1');
  });
}
