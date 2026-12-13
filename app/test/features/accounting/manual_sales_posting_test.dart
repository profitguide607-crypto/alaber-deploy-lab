import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/features/accounting/default_chart_of_accounts.dart';
import 'package:app/features/accounting/manual_sales_posting.dart';
import 'package:app/features/catalog/engine/catalog_stock.dart';
import 'package:app/features/purchasing/purchase_posting.dart';
import 'package:app/features/reports/report_catalog.dart';
import 'package:app/features/reports/report_record_reader.dart';

void main() {
  late LocalDatabase db;
  late LocalEntityStore store;
  late SalesPostingEngine sales;
  late PurchasePostingEngine purchasing;

  setUp(() {
    db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    store = LocalEntityStore(db);
    store.put(
      type: 'company',
      id: 'c-1',
      payload: {
        'id': 'c-1',
        'local_only': true,
        'is_active': true,
        'functional_currency': 'YER',
        'name_ar': 'شركة تجريبية',
      },
    );
    store.put(
      type: 'company_currency',
      id: 'c-1',
      payload: {'functional_currency': 'YER'},
    );
    store.put(
      type: 'currency',
      id: 'YER',
      payload: {'code': 'YER', 'minor_unit': 0, 'is_active': true},
    );
    store.put(
      type: 'warehouse',
      id: 'w-1',
      payload: {
        '_company': 'c-1',
        'company_id': 'c-1',
        'id': 'w-1',
        'is_active': true,
      },
    );
    store.put(
      type: 'product',
      id: 'p-1',
      payload: {
        'id': 'p-1',
        'company_id': 'c-1',
        'name_ar': 'صنف تجريبي',
        'stock': 0,
        'warehouse_id': 'w-1',
        'avg_cost_minor': 0,
      },
    );
    for (final supplier in ['sup-1']) {
      store.put(
        type: 'supplier_partner',
        id: supplier,
        payload: {
          '_company': 'c-1',
          'id': supplier,
          'partner_type': 'supplier',
          'approval_status': 'approved',
        },
      );
    }
    seedDefaultChart(store, companyId: 'c-1', functionalCurrency: 'YER');
    purchasing = PurchasePostingEngine(store);
    sales = SalesPostingEngine(store);
  });

  test('الدورة الكاملة: مشتريات → فاتورة مبيعات يدوية مرحّلة → مردود مرتبط', () {
    const purchaseLines = [
      PurchaseLineInput(productId: 'p-1', quantity: 10, unitCost: 1500),
    ];
    final purchasePreview = purchasing.previewInvoice(
      companyId: 'c-1',
      currency: 'YER',
      rateMicro: 1000000,
      lines: purchaseLines,
      supplierId: 'sup-1',
    );
    final purchase = purchasing.postInvoice(
      invoiceId: 'pinv-1',
      actor: 'owner',
      companyId: 'c-1',
      supplierId: 'sup-1',
      warehouseId: 'w-1',
      currency: 'YER',
      rateMicro: 1000000,
      lines: purchaseLines,
      expectedFinancialFingerprint: purchasePreview.financialFingerprint,
    );
    expect(purchase.entry.isBalanced, isTrue);
    expect(
      StockBook(store).availableQuantity(
        companyId: 'c-1',
        warehouseId: 'w-1',
        productId: 'p-1',
      ),
      10,
    );

    final posted = sales.postInvoice(
      invoiceId: 'ms1',
      actor: 'owner',
      companyId: 'c-1',
      customerId: 'cust-1',
      customerName: 'عميل آجل',
      warehouseId: 'w-1',
      currency: 'YER',
      rateMicro: 1000000,
      lines: const [
        SalesLineInput(productId: 'p-1', quantity: 4, unitCost: 2000, taxBp: 1000),
      ],
    );
    // 8000 صافي + 800 ضريبة = 8800 مستحق من العميل؛ القيد الواحد يشمل
    // تكلفة البضاعة المباعة 6000، فإجمالي القيد المتوازن 14800.
    expect(posted.subtotal, 8000);
    expect(posted.tax, 800);
    expect(posted.total, 8800);
    expect(posted.entry.isBalanced, isTrue);
    expect(posted.entry.totalDebit, posted.entry.totalCredit);
    expect(posted.entry.totalDebit, 14800);
    final receivableLine = posted.entry.lines.firstWhere(
      (l) => l.account == DefaultChart.codeReceivableGeneral,
    );
    expect(receivableLine.debit, 8800);

    // قيد وظيفي واحد مرحّل + حركة بيع مرتبطة به.
    expect(
      store.get(StockBook.journalType, 'msale:c-1:ms1'),
      isNotNull,
    );
    expect(store.get('catalog_stock_move', 'msale:c-1:ms1:p-1'), isNotNull);
    // المخزون نزل 10 → 6.
    expect(
      StockBook(store).availableQuantity(
        companyId: 'c-1',
        warehouseId: 'w-1',
        productId: 'p-1',
      ),
      6,
    );
    // دفتر العميل: مدين 8800.
    expect(sales.customerBalance('c-1', 'cust-1'), 8800);

    // مردود مرتبط بالفاتورة: بندين من أصل أربعة (نِسب الفاتورة نفسها).
    final returned = sales.postReturn(
      returnId: 'msr1',
      actor: 'owner',
      companyId: 'c-1',
      invoiceId: 'ms1',
      lines: const [
        SalesLineInput(productId: 'p-1', quantity: 2, unitCost: 2000, taxBp: 1000),
      ],
    );
    // نصيب المُرجَّع: 4400 إرجاع للعميل + 3000 مخزون = قيد واحد 7400.
    expect(returned.entry.isBalanced, isTrue);
    expect(returned.entry.totalDebit, 7400);
    expect(returned.entry.totalCredit, 7400);
    // رصيد العميل 8800 − 4400 = 4400.
    expect(sales.customerBalance('c-1', 'cust-1'), 4400);
    // المخزون عاد 6 → 8.
    expect(
      StockBook(store).availableQuantity(
        companyId: 'c-1',
        warehouseId: 'w-1',
        productId: 'p-1',
      ),
      8,
    );

    // لا يُرجَع أكثر من المتبقي (المتبقي 2).
    expect(
      () => sales.postReturn(
        returnId: 'msr2',
        actor: 'owner',
        companyId: 'c-1',
        invoiceId: 'ms1',
        lines: const [
          SalesLineInput(productId: 'p-1', quantity: 5, unitCost: 2000),
        ],
      ),
      throwsA(isA<StateError>()),
    );
    // مردود بلا فاتورة أصل ← مرفوض.
    expect(
      () => sales.postReturn(
        returnId: 'msr3',
        actor: 'owner',
        companyId: 'c-1',
        invoiceId: 'nope',
        lines: const [
          SalesLineInput(productId: 'p-1', quantity: 1, unitCost: 2000),
        ],
      ),
      throwsA(isA<StateError>()),
    );

    // البحث برقم الفاتورة يجلبها مع المتبقي لكل صنف.
    final view = sales.invoiceView('c-1', 'ms1');
    expect(view, isNotNull);
    expect(view!.invoiceId, 'ms1');
    expect(view.lines.single.invoiced, 4);
    expect(view.lines.single.remaining, 2);

    // إعادة نفس الفاتورة بنفس التوقيع = إعادة قراءة لا كتابة ثانية.
    final again = sales.postInvoice(
      invoiceId: 'ms1',
      actor: 'owner',
      companyId: 'c-1',
      customerId: 'cust-1',
      warehouseId: 'w-1',
      currency: 'YER',
      rateMicro: 1000000,
      lines: const [
        SalesLineInput(productId: 'p-1', quantity: 4, unitCost: 2000, taxBp: 1000),
      ],
    );
    expect(again.total, 8800);
  });

  test('البيع النقدي يدين الصندوق ولا يفتح دفتر عميل', () {
    const purchase2Lines = [
      PurchaseLineInput(productId: 'p-1', quantity: 5, unitCost: 1000),
    ];
    final purchase2Preview = purchasing.previewInvoice(
      companyId: 'c-1',
      currency: 'YER',
      rateMicro: 1000000,
      lines: purchase2Lines,
      supplierId: 'sup-1',
    );
    purchasing.postInvoice(
      invoiceId: 'pinv-2',
      actor: 'owner',
      companyId: 'c-1',
      supplierId: 'sup-1',
      warehouseId: 'w-1',
      currency: 'YER',
      rateMicro: 1000000,
      lines: purchase2Lines,
      expectedFinancialFingerprint: purchase2Preview.financialFingerprint,
    );
    final posted = sales.postInvoice(
      invoiceId: 'ms2',
      actor: 'owner',
      companyId: 'c-1',
      customerId: 'cust-2',
      warehouseId: 'w-1',
      currency: 'YER',
      rateMicro: 1000000,
      cash: true,
      lines: const [
        SalesLineInput(productId: 'p-1', quantity: 2, unitCost: 1200),
      ],
    );
    final cashLine = posted.entry.lines.firstWhere((l) => l.debit > 0);
    expect(cashLine.account, DefaultChart.codeCashDrawer);
    expect(sales.customerBalance('c-1', 'cust-2'), 0);
    expect(posted.entry.isBalanced, isTrue);
  });

  test('كتالوج التقارير يعرض فواتير المبيعات اليدوية ومردوداتها من نفس السجلات', () {
    const purchase3Lines = [
      PurchaseLineInput(productId: 'p-1', quantity: 8, unitCost: 1000),
    ];
    final purchase3Preview = purchasing.previewInvoice(
      companyId: 'c-1',
      currency: 'YER',
      rateMicro: 1000000,
      lines: purchase3Lines,
      supplierId: 'sup-1',
    );
    purchasing.postInvoice(
      invoiceId: 'pinv-3',
      actor: 'owner',
      companyId: 'c-1',
      supplierId: 'sup-1',
      warehouseId: 'w-1',
      currency: 'YER',
      rateMicro: 1000000,
      lines: purchase3Lines,
      expectedFinancialFingerprint: purchase3Preview.financialFingerprint,
    );
    sales.postInvoice(
      invoiceId: 'ms3',
      actor: 'owner',
      companyId: 'c-1',
      customerId: 'cust-3',
      customerName: 'عميل تقارير',
      warehouseId: 'w-1',
      currency: 'YER',
      rateMicro: 1000000,
      lines: const [
        SalesLineInput(productId: 'p-1', quantity: 3, unitCost: 1500),
      ],
    );
    sales.postReturn(
      returnId: 'msr3',
      actor: 'owner',
      companyId: 'c-1',
      invoiceId: 'ms3',
      lines: const [
        SalesLineInput(productId: 'p-1', quantity: 1, unitCost: 1500),
      ],
    );
    final from = DateTime.utc(2026, 1, 1);
    final to = DateTime.utc(2026, 12, 31);
    final invoices = ReportRecordReader(store, 'c-1').read(
      reportDefinition('manual-sales-invoices'),
      from,
      to,
      null,
    );
    expect(invoices.rows.length, 1);
    expect(invoices.rows.first['reference'], 'ms3');
    expect(invoices.rows.first['status'], 'posted');
    final returns = ReportRecordReader(store, 'c-1').read(
      reportDefinition('manual-sales-returns'),
      from,
      to,
      null,
    );
    expect(returns.rows.length, 1);
    expect(returns.rows.first['reference'], 'ms3');
  });
}
