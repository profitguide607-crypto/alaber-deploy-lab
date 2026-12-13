import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/features/accounting/default_chart_of_accounts.dart';
import 'package:app/features/catalog/engine/catalog_stock.dart';
import 'package:app/features/purchasing/purchase_posting.dart';

void main() {
  late LocalDatabase db;
  late LocalEntityStore store;
  late PurchasePostingEngine engine;

  setUp(() {
    db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    store = LocalEntityStore(db);
    store.put(
      type: 'company',
      id: 'c-1',
      payload: <String, dynamic>{
        'id': 'c-1',
        'local_only': true,
        'is_active': true,
        'functional_currency': 'YER',
      },
    );
    store.put(
      type: 'company_currency',
      id: 'c-1',
      payload: <String, dynamic>{'functional_currency': 'YER'},
    );
    store.put(
      type: 'currency',
      id: 'YER',
      payload: <String, dynamic>{'code': 'YER', 'minor_unit': 0, 'is_active': true},
    );
    store.put(
      type: 'currency',
      id: 'USD',
      payload: <String, dynamic>{'code': 'USD', 'minor_unit': 2, 'is_active': true},
    );
    for (final supplier in ['sup-1', 'sup-2', 'sup-3']) {
      store.put(
        type: 'supplier_partner',
        id: supplier,
        payload: <String, dynamic>{
          '_company': 'c-1',
          'id': supplier,
          'partner_type': 'supplier',
          'approval_status': 'approved',
        },
      );
    }
    store.put(
      type: 'warehouse',
      id: 'w-1',
      payload: <String, dynamic>{
        '_company': 'c-1',
        'company_id': 'c-1',
        'id': 'w-1',
        'is_active': true,
      },
    );
    store.put(
      type: 'product',
      id: 'p-1',
      payload: <String, dynamic>{
        'id': 'p-1',
        'company_id': 'c-1',
        'name_ar': 'صنف تجريبي',
        'stock': 0,
        'warehouse_id': 'w-1',
        'avg_cost_minor': 0,
      },
    );
    store.put(
      type: 'exchange_rate',
      id: 'c-1:USD:2026-01-01',
      payload: <String, dynamic>{
        '_company': 'c-1',
        'currency': 'USD',
        'base_currency': 'YER',
        'numerator': 30,
        'denominator': 1,
        'approval_status': 'approved',
        'approval_scope': 'local_company_manager',
        'approved_by': 'owner',
        'validFrom': '2026-01-01T00:00:00Z',
      },
    );
    seedDefaultChart(store, companyId: 'c-1', functionalCurrency: 'YER');
    engine = PurchasePostingEngine(store);
  });

  test('فاتورة مشتريات: قيد متوازن بعملتين + مخزون + رصيد مورد + متوسط تكلفة',
      () {
    const lines1 = <PurchaseLineInput>[
      PurchaseLineInput(
          productId: 'p-1', quantity: 10, unitCost: 1500, taxBp: 1500),
    ];
    final preview1 = engine.previewInvoice(
      companyId: 'c-1',
      currency: 'USD',
      rateMicro: 30000000,
      lines: lines1,
      supplierId: 'sup-1',
    );
    final PurchasePosting posted = engine.postInvoice(
      invoiceId: 'inv-1',
      actor: 'owner',
      companyId: 'c-1',
      supplierId: 'sup-1',
      warehouseId: 'w-1',
      currency: 'USD',
      rateMicro: 30000000,
      lines: lines1,
      expectedFinancialFingerprint: preview1.financialFingerprint,
    );

    // عملة الفاتورة: 15,000 مخزون + 2,250 ضريبة = 17,250 مورد.
    expect(posted.subtotal, 15000);
    expect(posted.tax, 2250);
    expect(posted.total, 17250);
    expect(posted.entry.isBalanced, isTrue);
    expect(posted.entry.totalDebit, posted.entry.totalCredit);
    // عملة الأساس: 17,250 × 0.3 = 5,175 — قيد وظيفي واحد.
    expect(posted.totalBase, 5175);
    expect(posted.entry.totalDebit, 5175);
    expect(posted.entry.totalCredit, 5175);

    // قيد وظيفي واحد مرحّل في الدفتر.
    expect(store.get(StockBook.journalType, 'purchase:c-1:inv-1'), isNotNull);

    // المخزون زاد 10 ومتوسط التكلفة = 1,500.
    expect(
      StockBook(store).availableQuantity(
          companyId: 'c-1', warehouseId: 'w-1', productId: 'p-1'),
      10,
    );
    // القيمة الدقيقة محفوظة في حركة المخزون (بالوظيفية): 450 = 1500 × 0.3.
    final moveRow = store.get('catalog_stock_move', 'purchase:c-1:inv-1:p-1');
    expect(moveRow, isNotNull);
    expect((moveRow!['unit_cost'] as num).toInt(), 450);

    // المورد دائن بعملة الفاتورة 17,250.
    expect(engine.supplierBalance('c-1', 'sup-1'), 17250);

    // التكرار مرفوض.
    expect(
      () => engine.postInvoice(
        invoiceId: 'inv-1',
      actor: 'owner',
        companyId: 'c-1',
        supplierId: 'sup-1',
        warehouseId: 'w-1',
        currency: 'USD',
        rateMicro: 30000000,
        lines: const <PurchaseLineInput>[
          PurchaseLineInput(productId: 'p-1', quantity: 1, unitCost: 1),
        ],
      ),
      throwsA(isA<StateError>()),
    );
  });

  test('مردود مشتريات: قيد عكسي متوازن + خصم مخزون + تخفيض المورد + منع التجاوز',
      () {
    const inv2Lines = <PurchaseLineInput>[
      PurchaseLineInput(
          productId: 'p-1', quantity: 10, unitCost: 1500, taxBp: 1500),
    ];
    final inv2Preview = engine.previewInvoice(
      companyId: 'c-1',
      currency: 'USD',
      rateMicro: 30000000,
      lines: inv2Lines,
      supplierId: 'sup-2',
    );
    engine.postInvoice(
      invoiceId: 'inv-2',
      actor: 'owner',
      companyId: 'c-1',
      supplierId: 'sup-2',
      warehouseId: 'w-1',
      currency: 'USD',
      rateMicro: 30000000,
      lines: inv2Lines,
      expectedFinancialFingerprint: inv2Preview.financialFingerprint,
    );

    const returnLines = <PurchaseLineInput>[
      PurchaseLineInput(
          productId: 'p-1', quantity: 4, unitCost: 1500, taxBp: 1500),
    ];
    final previewReturn1 = engine.previewReturn(
      invoiceId: 'inv-2',
      companyId: 'c-1',
      supplierId: 'sup-2',
      warehouseId: 'w-1',
      currency: 'USD',
      rateMicro: 30000000,
      lines: returnLines,
    );
    final PurchasePosting returned = engine.postReturn(
      returnId: 'ret-1',
      invoiceId: 'inv-2',
      actor: 'owner',
      companyId: 'c-1',
      supplierId: 'sup-2',
      warehouseId: 'w-1',
      currency: 'USD',
      rateMicro: 30000000,
      lines: returnLines,
      expectedFinancialFingerprint: previewReturn1.financialFingerprint,
    );

    expect(returned.subtotal, 6000);
    expect(returned.tax, 900);
    expect(returned.total, 6900);
    expect(returned.entry.isBalanced, isTrue);
    expect(returned.entry.totalDebit, 2070);
    expect(returned.entry.totalCredit, 2070);
    expect(returned.totalBase, 2070);

    // المخزون نزل من 10 إلى 6.
    expect(
      StockBook(store).availableQuantity(
          companyId: 'c-1', warehouseId: 'w-1', productId: 'p-1'),
      6,
    );
    // مردود بلا استرداد مالي مرتبط يبقى دينًا على المورد:
    // 5,175 + 5,175 = 10,350 (إشعار دائن للمورد).
    expect(engine.supplierBalance('c-1', 'sup-2'), 10350);

    // إرجاع 7 والمتاح 6 فقط ← مرفوض.
    expect(
      () => engine.postReturn(
        returnId: 'ret-2',
        invoiceId: 'inv-2',
      actor: 'owner',
        companyId: 'c-1',
        supplierId: 'sup-2',
        warehouseId: 'w-1',
        currency: 'USD',
        rateMicro: 30000000,
        lines: const <PurchaseLineInput>[
          PurchaseLineInput(productId: 'p-1', quantity: 7, unitCost: 1500),
        ],
      ),
      throwsA(isA<StateError>()),
    );
    // إرجاع بلا فاتورة أصل ← مرفوض.
    expect(
      () => engine.postReturn(
        returnId: 'ret-3',
        actor: 'owner',
        invoiceId: 'nope',
        companyId: 'c-1',
        supplierId: 'sup-2',
        warehouseId: 'w-1',
        currency: 'USD',
        rateMicro: 30000000,
        lines: const <PurchaseLineInput>[
          PurchaseLineInput(productId: 'p-1', quantity: 1, unitCost: 1500),
        ],
      ),
      throwsA(isA<StateError>()),
    );
  });

  test('الدفع النقدي يخصم من حساب الصندوق بدل حساب المورد', () {
    const cashLines = <PurchaseLineInput>[
      PurchaseLineInput(productId: 'p-1', quantity: 2, unitCost: 500),
    ];
    final cashPreview = engine.previewInvoice(
      companyId: 'c-1',
      currency: 'YER',
      rateMicro: 1000000,
      lines: cashLines,
      cash: true,
      supplierId: 'sup-3',
    );
    final PurchasePosting posted = engine.postInvoice(
      invoiceId: 'inv-3',
      actor: 'owner',
      companyId: 'c-1',
      supplierId: 'sup-3',
      warehouseId: 'w-1',
      currency: 'YER',
      rateMicro: 1000000,
      cash: true,
      lines: cashLines,
      expectedFinancialFingerprint: cashPreview.financialFingerprint,
    );
    final String credit =
        posted.entry.lines.firstWhere((l) => l.credit > 0).account;
    expect(credit, DefaultChart.codeCashDrawer);
    expect(engine.supplierBalance('c-1', 'sup-3'), 0);
    expect(posted.totalBase, 1000);
  });
}
