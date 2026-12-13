import 'package:app/core/widgets/accessible_payment_text.dart';
import 'package:app/features/accounting/bank_accounts_repository.dart';
import 'package:app/features/accounting/wallet_accounts_repository.dart';
import 'package:app/features/orders/customer_statement_strings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('bank displays linked ledger code not destination setup code', () {
    final row = BankLedgerAccount.fromJson({
      'id': 'fixture-bank',
      'code': 'DESTINATION-CODE',
      'ledger_code': '1110',
      'ledger_account_id': 'fixture-company:1110',
    });
    expect(row.code, '1110');
    expect(row.ledgerAccountId, 'fixture-company:1110');
  });
  test(
    'wallet displays linked ledger code without changing account identity',
    () {
      final row = WalletLedgerAccount.fromJson({
        'id': 'fixture-wallet',
        'code': 'DESTINATION-CODE',
        'ledger_code': '1130',
        'ledger_account_id': 'fixture-company:1130',
      });
      expect(row.code, '1130');
      expect(row.ledgerAccountId, 'fixture-company:1130');
    },
  );
  testWidgets(
    'payment account remains selectable and exposed to accessibility',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AccessiblePaymentText('حساب الشركة: ISOLATED-ACCOUNT'),
          ),
        ),
      );
      expect(
        find.bySemanticsLabel('حساب الشركة: ISOLATED-ACCOUNT'),
        findsOneWidget,
      );
      expect(find.byType(SelectableText), findsOneWidget);
      semantics.dispose();
    },
  );
  testWidgets('customer search is not labeled as retry', (tester) async {
    String? search, retry;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        home: Builder(
          builder: (context) {
            final s = CustomerStatementStrings(context);
            search = s.search;
            retry = s.retry;
            return const SizedBox();
          },
        ),
      ),
    );
    expect(search, isNot(retry));
  });
}
