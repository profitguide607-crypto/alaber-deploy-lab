part of 'catalog_engine_repository.dart';

extension _CatalogStockAdjustment on CatalogEngineRepository {
  bool _postStockAdjustment({
    required CatalogEngineDraft draft,
    required int beforeQuantity,
    required int difference,
    required String? actor,
    required String? operationId,
    required String? reason,
    required int? expectedQuantity,
  }) {
    final company = draft.companyId!,
        warehouse = draft.warehouseId!,
        product = draft.id!;
    if (actor == null ||
        actor.isEmpty ||
        operationId == null ||
        operationId.length < 16 ||
        (reason?.length ?? 0) > 1000 ||
        expectedQuantity != beforeQuantity) {
      throw StateError('stock_adjustment_evidence_or_quantity_changed');
    }
    final c = store.get('company', company);
    if (!(c?['local_only'] == true || c?['local_only'] == 1)) {
      throw StateError('catalog_stock_local_only');
    }
    final currency = '${c?['functional_currency'] ?? c?['currency'] ?? ''}';
    if (currency != draft.currency ||
        !RegExp(r'^[A-Z]{3}$').hasMatch(currency)) {
      throw StateError('stock_currency_conversion_required');
    }
    final accounts = store
        .list('ledger_account')
        .where(
          (a) =>
              (a['_company'] ?? a['company_id']) == company &&
              a['role'] == ChartRole.inventoryMain &&
              a['account_type'] == 'asset' &&
              (a['is_active'] == true || a['is_active'] == 1) &&
              (a['is_posting'] == true || a['is_posting'] == 1),
        )
        .toList();
    if (accounts.length != 1) {
      throw StateError('stock_inventory_account_requires_configuration');
    }
    final inventory = '${accounts.single['code']}';
    final mapping = LocalCostPolicy(
      store,
      company,
    ).mapping('stock_adjustment_account_id', currency);
    stock.reconcileInventory(
      companyId: company,
      currency: currency,
      inventoryAccount: inventory,
    );
    final history = stock
        .moves(companyId: company, productId: product)
        .where((m) => m.warehouseId == warehouse)
        .toList();
    // An unproven product-card opening is never manufactured into a receipt.
    if (!history.any((m) => m.kind == StockMoveKind.receipt) &&
        beforeQuantity != 0) {
      throw StateError('stock_opening_receipt_required');
    }
    final quantity = difference.abs();
    int value;
    if (difference < 0) {
      value = stock
          .valuation(
            companyId: company,
            warehouseId: warehouse,
            productId: product,
            currency: currency,
            inventoryAccount: inventory,
          )
          .costFor(quantity);
    } else {
      final amount = BigInt.from(quantity) * BigInt.from(draft.costPrice);
      if (draft.costPrice <= 0 || amount > BigInt.from(9007199254740991)) {
        throw StateError('stock_adjustment_positive_cost_required');
      }
      value = amount.toInt(); // Explicit unit cost entered for this count gain.
    }
    final id = 'stock-count:$company:$operationId';
    if (store.get('inventory_adjustment', id) != null) {
      throw StateError('stock_adjustment_replay_requires_review');
    }
    final move = StockMove(
      id: id,
      companyId: company,
      warehouseId: warehouse,
      productId: product,
      kind: difference > 0 ? StockMoveKind.receipt : StockMoveKind.issue,
      quantity: quantity,
      unitCost: value ~/ quantity,
      totalCostMinor: value,
      currency: currency,
      at: DateTime.now().toUtc(),
    );
    final entry = move.toEntry(
      inventory: inventory,
      payable: '${mapping['account_code']}',
    );
    if (!stock.postWithEntry(move, entry)) {
      throw StateError('stock_adjustment_replay_requires_review');
    }
    final record = <String, dynamic>{
      'id': id,
      'company_id': company,
      'warehouse_id': warehouse,
      'product_id': product,
      'before_quantity': beforeQuantity,
      'after_quantity': draft.stockQty,
      'quantity_delta': difference,
      'value_minor': value,
      'currency': currency,
      'valuation_method': difference < 0
          ? 'remaining_exact_weighted_cost'
          : 'explicit_count_gain_cost',
      'unit_cost_input': difference > 0 ? draft.costPrice : null,
      'actor_id': actor,
      'reason': reason?.trim() ?? '',
      'cost_mapping': mapping,
      'journal_id': entry.id,
      'stock_move_id': move.id,
      'created_at': move.at.toIso8601String(),
      'immutable': true,
    };
    if (store.database.hasOutstandingSyncOperation(
          'inventory_adjustment',
          id,
        ) ||
        store.database.hasOutstandingSyncOperation('audit_event', id)) {
      throw StateError('stock_adjustment_pending_sync_requires_review');
    }
    store.put(type: 'inventory_adjustment', id: id, payload: record);
    store.put(
      type: 'audit_event',
      id: id,
      payload: {...record, 'action': 'local_inventory_count_adjustment'},
    );
    if (store.get('inventory_adjustment', id)?['journal_id'] != entry.id ||
        store.get('audit_event', id)?['actor_id'] != actor) {
      throw StateError('stock_adjustment_write_not_persisted');
    }
    stock.reconcileInventory(
      companyId: company,
      currency: currency,
      inventoryAccount: inventory,
    );
    final after = stock.valuation(
      companyId: company,
      warehouseId: warehouse,
      productId: product,
      currency: currency,
      inventoryAccount: inventory,
    );
    if (after.quantity != draft.stockQty) {
      throw StateError('stock_adjustment_quantity_mismatch');
    }
    return true;
  }
}
