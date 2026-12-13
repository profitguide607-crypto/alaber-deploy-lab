import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/accounting/manual_sales_payment_selector.dart';
import 'package:app/features/orders/customer_statement_repository.dart';

void main() {
  const cashCustomer = StatementCustomer(
    id: 'cash-customer',
    name: 'عميل نقدي',
    type: 'cash',
    creditStatus: 'cash',
  );
  const approvedCreditCustomer = StatementCustomer(
    id: 'credit-customer',
    name: 'عميل آجل',
    type: 'credit',
    creditStatus: 'approved',
  );

  // عقد R157 (cd3713e7): كلا الخيارين متاحان دائماً بلا بوابة اعتماد آجل —
  // الآجل يرحّل على الذمم محلياً، والنقدي يتبع الصلاحية وتفضيل الشاشة.
  test('preferred cash stays cash when cash is usable; otherwise credit', () {
    final cash = resolveManualSalesTender(
      customers: [cashCustomer],
      customerId: cashCustomer.id,
      canUseCash: true,
      preferredMethod: 'cash',
    );
    expect(cash.canUseCredit, isTrue);
    expect(cash.paymentMethod, 'cash');

    final forcedCredit = resolveManualSalesTender(
      customers: [cashCustomer],
      customerId: cashCustomer.id,
      canUseCash: true,
      preferredMethod: 'credit',
    );
    expect(forcedCredit.canUseCredit, isTrue);
    expect(forcedCredit.paymentMethod, 'credit');
  });

  test('credit settlement is always available (no approved-credit gate)', () {
    final approved = resolveManualSalesTender(
      customers: [approvedCreditCustomer],
      customerId: approvedCreditCustomer.id,
      canUseCash: false,
      preferredMethod: 'credit',
    );
    expect(approved.canUseCredit, isTrue);
    expect(approved.paymentMethod, 'credit');

    final fallback = resolveManualSalesTender(
      customers: [cashCustomer],
      customerId: cashCustomer.id,
      canUseCash: false,
      preferredMethod: 'cash',
    );
    expect(fallback.paymentMethod, 'credit');
  });
}
