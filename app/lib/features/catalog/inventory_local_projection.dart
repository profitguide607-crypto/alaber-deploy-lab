import '../../core/database/local_entity_store.dart';
import 'engine/catalog_stock.dart';

/// Read projection of the existing stock book, not a second inventory ledger.
/// Historical costing/FX remains server-owned; local values use catalog cost.
class InventoryLocalProjection {
  InventoryLocalProjection(this.store);
  final LocalEntityStore store;

  List<Map<String, dynamic>> variants(String company) => [
    for (final p in store.list('product').where((p) => p['company_id'] == company))
      {...p, 'id': p['id'], 'variant_id': p['id'], 'variant_sku': p['sku'],
        'product_sku': p['sku'], 'product_name_ar': p['name_ar'] ?? p['name'],
        'product_name_en': p['name_en'] ?? p['name_ar'] ?? p['name'],
        'variant_name': p['sku'] ?? ''},
  ];

  List<Map<String, dynamic>> valuation(String company) {
    final book = StockBook(store);
    final products = store.list('product').where((p) => p['company_id'] == company);
    return [for (final warehouse in store.list('warehouse').where((w) => w['company_id'] == company))
      _value(book, company, warehouse, products)];
  }

  Map<String, dynamic> _value(StockBook book, String company,
      Map<String, dynamic> warehouse, Iterable<Map<String, dynamic>> products) {
    final id = '${warehouse['id']}';
    var units = 0, value = 0, stocked = 0;
    for (final product in products.where((p) => p['warehouse_id'] == id)) {
      final quantity = book.availableQuantity(companyId: company,
        warehouseId: id, productId: '${product['id']}');
      final cost = (product['cost_price'] ?? product['cost_price_minor']) as num? ?? 0;
      if (quantity > 0) stocked++;
      units += quantity;
      value += quantity * cost.toInt();
    }
    return {'warehouse_id': id, 'warehouse_name': warehouse['name_ar'] ?? warehouse['code'],
      'warehouse_code': warehouse['code'] ?? id, 'stocked_variants': stocked,
      'units': units, 'value_minor': value, 'local_estimate': true};
  }

  List<Map<String, dynamic>> movements(String company, String warehouse) => [
    for (final move in StockBook(store).moves(companyId: company).where((m) => m.warehouseId == warehouse))
      {'id': move.id, 'company_id': company, 'warehouse_id': warehouse,
        'variant_id': move.productId, 'movement_type': move.kind.name,
        'variant_sku': store.get('product', move.productId)?['sku'] ?? '',
        'source_id': move.id, 'reference': 'حركة محلية مرحلة', 'currency': move.currency,
        'quantity_delta': move.signedQty, 'unit_cost_minor': move.unitCost,
        'product_name_ar': store.get('product', move.productId)?['name_ar'] ?? move.productId,
        'created_at': move.at.toIso8601String(), 'posted': true},
  ];
}
