import '../../accounting/default_chart_of_accounts.dart';
import '../order_stock_reservations.dart';

import 'dart:convert';

import '../../../core/database/local_entity_store.dart';
import '../../../core/database/local_database.dart';
import '../../accounting/local_journal.dart';

part 'catalog_stock_valuation.dart';

enum StockMoveKind { receipt, issue, sale, returnIn, adjust }

/// حركة مخزون واحدة: كل حركة تُرحَّل بقيد محاسبي ثابت لا يُعدَّل بعد إنشائه.
class StockMove {
  const StockMove({
    required this.id,
    required this.companyId,
    required this.warehouseId,
    required this.productId,
    required this.kind,
    required this.quantity,
    required this.unitCost,
    required this.currency,
    required this.at,
    this.totalCostMinor,
  });

  final String id;
  final String companyId;
  final String warehouseId;
  final String productId;
  final StockMoveKind kind;
  final int quantity;
  final int unitCost;
  final String currency;
  final DateTime at;

  /// Exact carrying value. Historical movements retain quantity × unitCost.
  final int? totalCostMinor;
  int get totalCost => totalCostMinor ?? quantity * unitCost;
  int get signedQty => switch (kind) {
    StockMoveKind.receipt || StockMoveKind.returnIn => quantity,
    StockMoveKind.issue || StockMoveKind.sale => -quantity,
    StockMoveKind.adjust => quantity,
  };

  /// قيد الحركة: إدخال مخزون = مدين مخزون/دائن دائنون، إخراج = العكس،
  /// والبيع يخرج من المخزون إلى التكلفة.
  JournalEntry toEntry({
    String inventory = DefaultChart.codeInventoryMain,
    String payable = DefaultChart.codeSupplier1,
    String cogs = DefaultChart.codeCogs,
  }) {
    if (quantity <= 0) throw ArgumentError('الكمية يجب أن تكون أكبر من صفر');
    final int value = totalCost;
    final List<JournalLine> lines = switch (kind) {
      StockMoveKind.receipt => <JournalLine>[
        JournalLine(account: inventory, debit: value, memo: 'إدخال مخزون'),
        JournalLine(account: payable, credit: value, memo: 'مستحق للمورد'),
      ],
      StockMoveKind.returnIn => <JournalLine>[
        JournalLine(
          account: inventory,
          debit: value,
          memo: 'استلام مرتجع مبيعات',
        ),
        JournalLine(account: cogs, credit: value, memo: 'عكس تكلفة المبيعات'),
      ],
      StockMoveKind.issue => <JournalLine>[
        JournalLine(account: payable, debit: value, memo: 'صرف مخزون'),
        JournalLine(account: inventory, credit: value, memo: 'خروج مخزون'),
      ],
      StockMoveKind.sale => <JournalLine>[
        JournalLine(account: cogs, debit: value, memo: 'تكلفة مبيعات'),
        JournalLine(account: inventory, credit: value, memo: 'صرف للبيع'),
      ],
      StockMoveKind.adjust => <JournalLine>[
        JournalLine(
          account: value >= 0 ? inventory : payable,
          debit: value.abs(),
          memo: 'تسوية',
        ),
        JournalLine(
          account: value >= 0 ? payable : inventory,
          credit: value.abs(),
          memo: 'تسوية',
        ),
      ],
    };
    return JournalEntry(
      id: 'stock-$id',
      companyId: companyId,
      currency: currency,
      memo: 'حركة مخزون ${kind.name} · $quantity × $unitCost',
      lines: lines,
      bookedAt: at,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'company_id': companyId,
    'warehouse_id': warehouseId,
    'product_id': productId,
    'kind': kind.name,
    'quantity': quantity,
    'signed_qty': signedQty,
    'unit_cost': unitCost,
    if (totalCostMinor != null) 'total_cost_minor': totalCostMinor,
    'currency': currency,
    'at': at.toIso8601String(),
  };
}

/// أرصدة المخزون لكل (منتج، مستودع) محسوبة من الحركات — لا رقم مخزَّن قد يكذب.
class StockBook {
  StockBook(this.store);
  final LocalEntityStore store;

  static const String type = 'catalog_stock_move';
  static const String journalType = 'catalog_journal_entry';

  List<StockMove> moves({String? companyId, String? productId}) {
    return store
        .list(type)
        .where(
          (Map<String, dynamic> row) =>
              (companyId == null || row['company_id'] == companyId) &&
              (productId == null || row['product_id'] == productId),
        )
        .map(
          (Map<String, dynamic> row) => StockMove(
            id: row['id']?.toString() ?? '',
            companyId: row['company_id']?.toString() ?? '',
            warehouseId: row['warehouse_id']?.toString() ?? '',
            productId: row['product_id']?.toString() ?? '',
            kind: StockMoveKind.values.firstWhere(
              (StockMoveKind k) => k.name == row['kind'],
              orElse: () => StockMoveKind.adjust,
            ),
            quantity: (row['quantity'] as num?)?.toInt() ?? 0,
            unitCost: (row['unit_cost'] as num?)?.toInt() ?? 0,
            totalCostMinor: row['total_cost_minor'] as int?,
            currency: row['currency']?.toString() ?? 'YER',
            at:
                DateTime.tryParse(row['at']?.toString() ?? '') ??
                DateTime.now(),
          ),
        )
        .toList(growable: false);
  }

  int availableQuantity({
    required String companyId,
    required String warehouseId,
    required String productId,
  }) {
    var total = 0;
    var hasReceipt = false;
    for (final StockMove move in moves(
      companyId: companyId,
      productId: productId,
    )) {
      if (move.warehouseId != warehouseId) continue;
      hasReceipt = hasReceipt || move.kind == StockMoveKind.receipt;
      total += move.signedQty;
    }
    // رصيد افتتاحي: منتج لم تُسجَّل له أي حركة مخزون يقرأ كميته من بطاقة
    // المنتج نفسها. بلا هذا يظهر المخزون صفراً رغم أن الكمية مُدخلة،
    // فتُعطَّل السلة وتُظنّ البيانات مفقودة.
    if (!hasReceipt) {
      final Map<String, dynamic>? row = store.get('product', productId);
      // الرصيد الافتتاحي يخصّ مستودع المنتج نفسه فقط؛ مستودع آخر لا يرثه.
      if (row?['company_id'] != companyId) return 0;
      final String? ownerWarehouse = row?['warehouse_id']?.toString();
      if (ownerWarehouse != null &&
          ownerWarehouse.isNotEmpty &&
          ownerWarehouse != warehouseId) {
        return 0;
      }
      final int opening =
          (row?['stock'] as num?)?.toInt() ??
          (row?['stock_qty'] as num?)?.toInt() ??
          (row?['quantity'] as num?)?.toInt() ??
          0;
      return (opening < 0 ? 0 : opening) + total;
    }
    return total;
  }

  /// On-hand remains untouched for valuation and inventory reports. Only
  /// purchasing availability subtracts open orders. Exclude the order being
  /// shipped/edited so its reservation is not charged twice.
  int sellableQuantity({
    required String companyId,
    required String warehouseId,
    required String productId,
    String? exceptOrder,
  }) {
    final onHand = availableQuantity(
      companyId: companyId,
      warehouseId: warehouseId,
      productId: productId,
    );
    final reserved = OrderStockReservations.reserved(
      orders: store.list('order'),
      company: companyId,
      warehouse: warehouseId,
      product: productId,
      exceptOrder: exceptOrder,
    );
    final remaining = onHand - reserved;
    return remaining < 0 ? 0 : remaining;
  }

  /// يرحّل الحركة: يكتب الحركة + قيدها في نفس الاستدعاء، ويرفض التكرار
  /// بنفس المعرّف حتى لا تتضاعف الكميات عند إعادة المزامنة.
  bool post(StockMove move) {
    return postWithEntry(move, move.toEntry());
  }

  /// Reuses the stock movement path for inventory-in-transit recognition.
  bool postWithEntry(StockMove move, JournalEntry entry) =>
      store.database.transaction(() => _postWithEntry(move, entry));

  bool _postWithEntry(StockMove move, JournalEntry entry) {
    final old = store.get(type, move.id);
    if (old != null) {
      final expected = move.toJson()..remove('at');
      final previous = Map<String, dynamic>.from(old)..remove('at');
      // Explicit exact values are an additive format, not a history migration.
      previous['total_cost_minor'] ??=
          (previous['quantity'] as int) * (previous['unit_cost'] as int);
      expected['total_cost_minor'] = move.totalCost;
      // JSON map insertion order is not an idempotency identity.
      if (previous.length != expected.length ||
          expected.keys.any((key) => previous[key] != expected[key])) {
        throw StateError('stock_idempotency_conflict');
      }
      final journal = store.get(journalType, entry.id);
      if (journal == null ||
          journal['company_id'] != move.companyId ||
          journal['currency'] != move.currency ||
          journal['total_debit'] != move.totalCost ||
          journal['total_credit'] != move.totalCost ||
          journal['lines'] is! List ||
          (journal['lines'] as List).length != entry.lines.length ||
          entry.lines.asMap().entries.any((line) {
            final saved = (journal['lines'] as List)[line.key];
            return saved is! Map ||
                saved['account'] != line.value.account ||
                saved['debit'] != line.value.debit ||
                saved['credit'] != line.value.credit;
          })) {
        throw StateError('stock_journal_evidence_required');
      }
      return false;
    }
    if (move.id.isEmpty ||
        move.companyId.isEmpty ||
        move.warehouseId.isEmpty ||
        move.productId.isEmpty ||
        move.quantity <= 0 ||
        move.unitCost < 0 ||
        move.unitCost > 9007199254740991 ||
        move.totalCost < 0 ||
        move.quantity > 9007199254740991 ||
        move.totalCost > 9007199254740991 ||
        !RegExp(r'^[A-Z]{3}$').hasMatch(move.currency) ||
        store.get(journalType, entry.id) != null) {
      throw StateError('stock_movement_invalid_or_journal_duplicate');
    }
    if (entry.companyId != move.companyId ||
        entry.currency != move.currency ||
        entry.totalDebit != move.totalCost) {
      throw StateError('stock_journal_mismatch');
    }
    if (!entry.isBalanced ||
        entry.lines.any(
          (line) =>
              line.debit < 0 ||
              line.credit < 0 ||
              line.debit > 9007199254740991 ||
              line.credit > 9007199254740991 ||
              (line.debit > 0 && line.credit > 0),
        )) {
      throw StateError('قيد مخزون غير متوازن: ${entry.id}');
    }
    final accounts = store
        .list('ledger_account')
        .where(
          (row) =>
              (row['_company'] ?? row['company_id']) == move.companyId &&
              (row['is_active'] == true || row['is_active'] == 1) &&
              (row['is_posting'] == true || row['is_posting'] == 1) &&
              '${row['currencies'] ?? row['supported_currencies'] ?? row['currency'] ?? ''}'
                  .split(RegExp(r'[^A-Z]+'))
                  .contains(move.currency),
        )
        .toList();
    if (entry.lines.any(
      (line) =>
          accounts.where((row) => row['code'] == line.account).length != 1,
    )) {
      throw StateError('stock_posting_account_invalid');
    }
    store.put(type: type, id: move.id, payload: move.toJson());
    store.put(
      type: journalType,
      id: entry.id,
      payload: <String, dynamic>{
        'id': entry.id,
        'company_id': entry.companyId,
        'currency': entry.currency,
        'memo': entry.memo,
        'booked_at': entry.bookedAt.toIso8601String(),
        'total_debit': entry.totalDebit,
        'total_credit': entry.totalCredit,
        'lines': entry.lines
            .map(
              (JournalLine l) => <String, dynamic>{
                'account': l.account,
                'debit': l.debit,
                'credit': l.credit,
                'memo': l.memo,
              },
            )
            .toList(),
        'immutable': true,
      },
    );
    final savedMove = store.get(type, move.id);
    final savedJournal = store.get(journalType, entry.id);
    if (savedMove == null ||
        savedJournal == null ||
        savedMove['quantity'] != move.quantity ||
        savedJournal['total_debit'] != move.totalCost ||
        savedJournal['total_credit'] != move.totalCost) {
      throw StateError('stock_atomic_write_not_persisted');
    }
    return true;
  }

  /// أرصدة كل الحسابات من القيود المرحّلة — دليل يُطابق دفتر اليومية.
  Map<String, int> trialBalance({String? companyId, String? currency}) {
    final codes = journalCurrencyTotals(companyId: companyId).keys;
    if (currency == null && codes.length > 1) {
      throw StateError('currency_selection_required');
    }
    final Map<String, int> out = <String, int>{};
    for (final Map<String, dynamic> row in store.list(journalType)) {
      if (companyId != null && row['company_id'] != companyId) continue;
      if (currency != null && row['currency'] != currency) continue;
      final List<dynamic> lines = (row['lines'] as List?) ?? const <dynamic>[];
      for (final dynamic raw in lines) {
        final Map<String, dynamic> line = Map<String, dynamic>.from(raw as Map);
        final String account = line['account']?.toString() ?? '';
        final int debit = (line['debit'] as num?)?.toInt() ?? 0;
        final int credit = (line['credit'] as num?)?.toInt() ?? 0;
        out[account] = (out[account] ?? 0) + debit - credit;
      }
    }
    return out;
  }

  Map<String, Map<String, int>> journalCurrencyTotals({String? companyId}) {
    final out = <String, Map<String, int>>{};
    for (final row in store.list(journalType)) {
      if (companyId != null && row['company_id'] != companyId) continue;
      final currency = '${row['currency'] ?? 'غير محدد — مراجعة'}';
      final totals = out.putIfAbsent(currency, () => {'debit': 0, 'credit': 0});
      totals['debit'] =
          totals['debit']! + ((row['total_debit'] as num?)?.toInt() ?? 0);
      totals['credit'] =
          totals['credit']! + ((row['total_credit'] as num?)?.toInt() ?? 0);
    }
    return out;
  }

  int _singleCurrencyTotal(String key) {
    final rows = journalCurrencyTotals();
    if (rows.length > 1) throw StateError('currency_selection_required');
    return rows.isEmpty ? 0 : rows.values.single[key]!;
  }

  int get journalTotalDebit => _singleCurrencyTotal('debit');
  int get journalTotalCredit => _singleCurrencyTotal('credit');

  String exportJson() => jsonEncode(<String, dynamic>{
    'moves': moves().map((StockMove m) => m.toJson()).toList(),
    'entries': store.list(journalType),
  });
}
