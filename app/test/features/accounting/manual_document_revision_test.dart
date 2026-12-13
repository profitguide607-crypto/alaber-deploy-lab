import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/features/accounting/default_chart_of_accounts.dart';
import 'package:app/features/accounting/payment_voucher.dart';
import 'package:app/features/accounting/manual_document_revision.dart';

/// R161: تعديل السندات اليدوية المرحّلة كوحدة آمنة واحدة.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late LocalDatabase db;
  late LocalEntityStore store;
  late PaymentVoucherService service;

  setUp(() {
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
    service = PaymentVoucherService(store);
  });

  String payeeCode() => '${service.payeeAccounts('a', 'YER').first['code']}';

  Map<String, dynamic> postVoucher({required String op, required int amount}) =>
      service.post(
        company: 'a',
        operationId: op,
        amountMinor: amount,
        currency: 'YER',
        at: DateTime.utc(2026, 12, 1),
        actor: 'owner',
        payeeName: 'مورد',
        counterpartyAccountCode: payeeCode(),
      );

  /// مدين − دائن لكل أسطر الدفتر على حساب الصندوق (لا حقل رصيد مخزَّن).
  int cashBalance() {
    final code = LocalSalesAccountingProbe.cashCode(store, 'a');
    var net = 0;
    for (final j in store.list('catalog_journal_entry')) {
      for (final line in (j['lines'] as List? ?? []).whereType<Map>()) {
        if ('${line['account']}' != code) continue;
        net +=
            ((line['debit'] as num?)?.toInt() ?? 0) -
            ((line['credit'] as num?)?.toInt() ?? 0);
      }
    }
    return net;
  }

  test('المدير المخوّل يعدّل سنداً مرحّلاً: إلغاء ثم إعادة ترحيل وتدقيق', () {
    final row = postVoucher(op: 'op-1', amount: 5000);
    final balanceBefore = cashBalance();
    final result = ManualDocumentRevisionService(store).revise(
      kind: 'payment_voucher',
      company: 'a',
      operationId: 'op-1',
      edited: {
        'amount_minor': 7000,
        'currency': 'YER',
        'payee_name': 'مورد معدّل',
        'reference': 'مرجع-2',
        'source_role': ChartRole.cashDrawer,
        'counterparty_account': payeeCode(),
        'lines': [
          {'side': 'debit', 'account': payeeCode(), 'amount_minor': 7000},
        ],
      },
      actorId: 'owner',
      actorName: 'المدير الرئيسي',
      isWorkspaceOwner: true,
      hasCompaniesManage: false,
    );
    // إعادة الترحيل تحت معرّف جديد ومرتبط بالقديم
    expect(result['voucher_number'], isNotNull);
    expect(result['supersedes'], 'op-1');
    // السجل القديم حُذف منطقيًا والجديد موجود
    expect(store.get('payment_voucher', 'a:op-1'), isNull);
    expect(store.get('payment_voucher', 'a:op-1-r2'), isNotNull);
    // قيد الإلغاء الحقيقي + قيد جديد = صافي أثر المبلغ الجديد 7000
    // القيد الأصلي دائن الصندوق 5000 → الإلغاء مدينه 5000 → الجديد دائنه 7000
    // قبل: −5000 (سند أصلي) → إلغاء +5000 → جديد −7000
    expect(cashBalance(), balanceBefore + 5000 - 7000);
    // سجل التدقيق يحمل قبل/بعد والمنفّذ
    final audit = store.get('audit_event', 'revision:a:payment_voucher:op-1');
    expect(audit, isNotNull);
    expect(audit!['actor_id'], 'owner');
    expect(audit['before']['amount_minor'], 5000);
    expect(audit['after']['amount_minor'], 7000);
    expect(audit['reversal_entry_id'], startsWith('rev:'));
    // القيد الأصلي سليم ولم يُكتب عليه
    expect(store.get('catalog_journal_entry', 'pv:a:op-1'), isNotNull);
    expect(RegExp(r'^\d+$').hasMatch('${row['voucher_number']}'), isTrue);
  });

  test('غير المخوّل مرفوض بلا أي أثر', () {
    postVoucher(op: 'op-2', amount: 3000);
    expect(
      () => ManualDocumentRevisionService(store).revise(
        kind: 'payment_voucher',
        company: 'a',
        operationId: 'op-2',
        edited: {'amount_minor': 1, 'currency': 'YER', 'lines': const []},
        actorId: 'staff',
        actorName: 'موظف',
        isWorkspaceOwner: false,
        hasCompaniesManage: false,
      ),
      throwsStateError,
    );
    // لا قيد إلغاء ولا حذف ولا تدقيق
    expect(store.get('payment_voucher', 'a:op-2'), isNotNull);
    expect(store.get('catalog_journal_entry', 'rev:pv:a:op-2'), isNull);
    expect(store.get('audit_event', 'revision:a:payment_voucher:op-2'), isNull);
  });

  test('فشل إعادة الترحيل يرجع كل شيء: لا مستند ملغى الترحيل', () {
    postVoucher(op: 'op-3', amount: 4000);
    final balanceBefore = cashBalance();
    expect(
      () => ManualDocumentRevisionService(store).revise(
        kind: 'payment_voucher',
        company: 'a',
        operationId: 'op-3',
        edited: {
          'amount_minor': 9999,
          'currency': 'YER',
          // حساب غير موجود في دليل الحسابات → payment_account_invalid
          'lines': [
            {'side': 'debit', 'account': 'zzz-nope', 'amount_minor': 9999},
          ],
        },
        actorId: 'owner',
        actorName: 'المدير',
        isWorkspaceOwner: true,
        hasCompaniesManage: false,
      ),
      throwsStateError,
    );
    // الوحدة الآمنة: السجل القديم باقٍ مرحّلاً، لا قيد إلغاء باقٍ،
    // لا تدقيق، والأرصدة كما كانت
    expect(store.get('payment_voucher', 'a:op-3'), isNotNull);
    expect(store.get('catalog_journal_entry', 'rev:pv:a:op-3'), isNull);
    expect(store.get('audit_event', 'revision:a:payment_voucher:op-3'), isNull);
    expect(cashBalance(), balanceBefore);
    // والمستند ما زال قابلًا للتعديل بنجاح بعد تصحيح المدخلات
    final ok = ManualDocumentRevisionService(store).revise(
      kind: 'payment_voucher',
      company: 'a',
      operationId: 'op-3',
      edited: {
        'amount_minor': 6000,
        'currency': 'YER',
        'lines': [
          {'side': 'debit', 'account': payeeCode(), 'amount_minor': 6000},
        ],
      },
      actorId: 'owner',
      actorName: 'المدير',
      isWorkspaceOwner: true,
      hasCompaniesManage: false,
    );
    expect(ok['supersedes'], 'op-3');
  });

  test('فاتورة مبيعات لها حركة مخزنية لاحقة يُمنع تعديلها مؤقتًا بتفسير', () {
    // فاتورة مرحّلة + حركة مخزون لاحقة على نفس الشركة (مردود/صرف لاحق)
    store.put(
      type: 'manual_sales_posting',
      id: 'a:inv-1',
      payload: {
        'id': 'a:inv-1',
        'invoice_id': 'inv-1',
        'company_id': 'a',
        'status': 'posted',
        'currency': 'YER',
        'booked_at': '2026-12-01T10:00:00.000Z',
        'lines': [],
      },
    );
    store.put(
      type: 'catalog_stock_move',
      id: 'msaler:a:ret-1:p-1',
      payload: {
        'id': 'msaler:a:ret-1:p-1',
        'company_id': 'a',
        'warehouse_id': 'w',
        'product_id': 'p-1',
        'kind': 'returnIn',
        'quantity': 1,
        'unit_cost': 1,
        'currency': 'YER',
        'at': '2026-12-02T10:00:00.000Z', // أحدث من الفاتورة
      },
    );
    expect(
      () => ManualDocumentRevisionService(store).revise(
        kind: 'manual_sales_posting',
        company: 'a',
        operationId: 'inv-1',
        edited: {'currency': 'YER', 'lines': const []},
        actorId: 'owner',
        actorName: 'المدير',
        isWorkspaceOwner: true,
        hasCompaniesManage: false,
      ),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'msg',
          'sales_invoice_has_later_stock_moves',
        ),
      ),
    );
    // الحجب مؤقت: لا إلغاء ولا حذف ولا تدقيق — الفاتورة كما هي
    expect(store.get('manual_sales_posting', 'a:inv-1'), isNotNull);
    expect(
      store.get('audit_event', 'revision:a:manual_sales_posting:inv-1'),
      isNull,
    );
  });

  test('إعادة تعديل مستند مُعدَّل مرفوضة (لا سلسلة تعديل مزدوجة)', () {
    postVoucher(op: 'op-4', amount: 2000);
    ManualDocumentRevisionService(store).revise(
      kind: 'payment_voucher',
      company: 'a',
      operationId: 'op-4',
      edited: {
        'amount_minor': 2500,
        'currency': 'YER',
        'lines': [
          {'side': 'debit', 'account': payeeCode(), 'amount_minor': 2500},
        ],
      },
      actorId: 'owner',
      actorName: 'المدير',
      isWorkspaceOwner: true,
      hasCompaniesManage: false,
    );
    expect(
      () => ManualDocumentRevisionService(store).revise(
        kind: 'payment_voucher',
        company: 'a',
        operationId: 'op-4',
        edited: {'amount_minor': 9, 'currency': 'YER', 'lines': const []},
        actorId: 'owner',
        actorName: 'المدير',
        isWorkspaceOwner: true,
        hasCompaniesManage: false,
      ),
      throwsStateError,
    );
    expect(store.list('catalog_journal_entry').length, greaterThan(0));
  });
}

/// قراءة كود الصندوق دون الاعتماد على تفاصيل داخلية.
class LocalSalesAccountingProbe {
  static String cashCode(LocalEntityStore store, String company) {
    final rows = store
        .list('ledger_account')
        .where(
          (r) =>
              r['_company'] == company &&
              r['role'] == 'cash_drawer' &&
              (r['is_posting'] == 1 || r['is_posting'] == true),
        )
        .toList();
    return '${rows.first['code']}';
  }
}
