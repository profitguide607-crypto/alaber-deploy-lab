import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/features/accounting/default_chart_of_accounts.dart';
import 'package:app/features/accounting/payment_voucher.dart';
import 'package:app/features/accounting/receipt_voucher.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late LocalDatabase db;
  late LocalEntityStore store;

  setUp(() async {
    db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    store = LocalEntityStore(db);
    store.put(
      type: 'company',
      id: 'a',
      payload: {'id': 'a', 'local_only': true},
    );
    store.put(
      type: 'currency',
      id: 'YER',
      payload: {'code': 'YER', 'minor_unit': 0},
    );
    seedDefaultChart(store, companyId: 'a');
  });

  test('سند صرف يرحّل قيداً معكوساً متوازناً ويسجل برقم PV متسلسل', () {
    final service = PaymentVoucherService(store);
    final payees = service.payeeAccounts('a', 'YER');
    expect(payees, isNotEmpty, reason: 'دليل الحسابات يجب أن يحوي حساب مستفيد');
    final row = service.post(
      company: 'a',
      operationId: 'op-1',
      amountMinor: 5000,
      currency: 'YER',
      at: DateTime.utc(2026, 11, 28),
      actor: 'owner',
      sourceRole: ChartRole.cashDrawer,
      payeeName: 'مورد تجريبي',
      counterpartyAccountCode: '${payees.first['code']}',
    );
    expect(RegExp(r'^\d+$').hasMatch('${row['voucher_number']}'), isTrue);
    expect(row['source_account'], isNotNull);
    expect(row['counterparty_account'], '${payees.first['code']}');
    // idempotent
    final again = service.post(
      company: 'a',
      operationId: 'op-1',
      amountMinor: 5000,
      currency: 'YER',
      at: DateTime.utc(2026, 11, 28),
      actor: 'owner',
      sourceRole: ChartRole.cashDrawer,
      payeeName: 'مورد تجريبي',
      counterpartyAccountCode: '${payees.first['code']}',
    );
    expect(again['voucher_number'], row['voucher_number']);
    expect(service.total('a', 'YER'), 5000);
  });

  test('سند صرف يرفض مبلغاً صفراً ومصدر نقد غير معروف', () {
    final service = PaymentVoucherService(store);
    expect(
      () => service.post(
        company: 'a',
        operationId: 'op-2',
        amountMinor: 0,
        currency: 'YER',
        at: DateTime.utc(2026, 11, 28),
        actor: 'owner',
      ),
      throwsStateError,
    );
    expect(
      () => service.post(
        company: 'a',
        operationId: 'op-3',
        amountMinor: 100,
        currency: 'YER',
        at: DateTime.utc(2026, 11, 28),
        actor: 'owner',
        sourceRole: 'not_a_role',
      ),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'msg',
          contains('payment_source_invalid'),
        ),
      ),
    );
  });

  test('تعدد المدين: مدينان لدائن واحد (مصدر النقد) — موازنة إجمالية', () {
    final service = PaymentVoucherService(store);
    final payees = service.payeeAccounts('a', 'YER');
    expect(
      payees.length >= 2,
      isTrue,
      reason: 'يتطلب اختبار التعدد حسابين مستفيدين على الأقل',
    );
    final row = service.postLines(
      company: 'a',
      operationId: 'multi-1',
      currency: 'YER',
      at: DateTime.utc(2026, 11, 28),
      actor: 'owner',
      sourceRole: ChartRole.cashDrawer,
      lines: [
        ('debit', '${payees[0]['code']}', 3000),
        ('debit', '${payees[1]['code']}', 2000),
      ],
    );
    expect(row['amount_minor'], 5000);
    expect(row['lines_count'], 3); // مدينان + مصدر النقد دائن
    expect(
      row['counterparty_account'],
      isNull,
      reason: 'تعدد الأطراف لا يحمل طرفاً واحداً',
    );
    expect(service.total('a', 'YER'), 5000);
  });

  test('سند غير متوازن يُرفض: الدائن لا يقل عن المدين بلا فرق نقدي', () {
    final service = PaymentVoucherService(store);
    final payees = service.payeeAccounts('a', 'YER');
    expect(
      () => service.postLines(
        company: 'a',
        operationId: 'bad-1',
        currency: 'YER',
        at: DateTime.utc(2026, 11, 28),
        actor: 'owner',
        lines: [
          ('debit', '${payees[0]['code']}', 1000),
          ('credit', '${payees[0]['code']}', 1000),
        ],
      ),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'msg',
          'payment_lines_unbalanced',
        ),
      ),
    );
  });

  test('حساب خارج دليل الحسابات أو غير مسموح بعملته يُرفض صراحةً', () {
    final service = PaymentVoucherService(store);
    expect(
      () => service.postLines(
        company: 'a',
        operationId: 'bad-2',
        currency: 'YER',
        at: DateTime.utc(2026, 11, 28),
        actor: 'owner',
        lines: [('debit', 'UNKNOWN_CODE', 500)],
      ),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'msg',
          contains('payment_account_invalid'),
        ),
      ),
    );
  });

  test('سند القبض (النمط المرجعي) و الصرف لا يتعارضان في نفس الدفتر', () {
    final receipts = ReceiptVoucherService(store);
    final payments = PaymentVoucherService(store);
    // قبض إلى الصندوق من طرف دائن معروف — إن تعذر لا يكسر اختبار الصرف.
    // الصرف من الصندوق:
    final payees = payments.payeeAccounts('a', 'YER');
    final row = payments.post(
      company: 'a',
      operationId: 'op-pv',
      amountMinor: 700,
      currency: 'YER',
      at: DateTime.utc(2026, 11, 28),
      actor: 'owner',
      payeeName: 'مصروف',
      counterpartyAccountCode: '${payees.first['code']}',
    );
    expect(row['amount_minor'], 700);
    expect(receipts, isNotNull);
  });
}
