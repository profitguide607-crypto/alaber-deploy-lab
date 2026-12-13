import '../../core/database/local_entity_store.dart';
import 'engine/catalog_stock.dart';

/// Read the SAME stock book used by local checkout. Never write a cached stock
/// figure back to products, and never treat remote snapshots as local stock.
class LocalStorefrontProjection {
  LocalStorefrontProjection(this.store);
  final LocalEntityStore store;

  Map<String, dynamic> product(Map<String, dynamic> row) {
    final company = '${row['company_id'] ?? row['companyId'] ?? ''}';
    final localCompany = store.get('company', company);
    if (!(localCompany?['local_only'] == true ||
        localCompany?['local_only'] == 1)) {
      return row;
    }
    final warehouse = '${row['warehouse_id'] ?? row['warehouseId'] ?? ''}';
    if (warehouse.isEmpty) {
      return {...row, 'availability_known': false, 'in_stock': false};
    }
    final variants = (row['variants'] as List? ?? const []).whereType<Map>();
    final projected = <Map<String, dynamic>>[];
    for (final variant in variants) {
      final id = '${variant['id'] ?? ''}';
      final registered = store.get('product', id);
      final mapped =
          registered != null &&
          registered['company_id'] == company &&
          registered['warehouse_id'] == warehouse;
      projected.add(
        mapped
            ? {...variant, ..._stock(company, warehouse, id)}
            : {...variant, 'availability_known': false, 'in_stock': false},
      );
    }
    return {
      ...row,
      ..._stock(company, warehouse, '${row['id']}'),
      if (projected.isNotEmpty) ...{
        'variants': projected,
        'availability_known': projected.any(
          (v) => v['availability_known'] == true,
        ),
        'in_stock': projected.any((v) => v['in_stock'] == true),
      },
    };
  }

  Map<String, dynamic> _stock(String company, String warehouse, String id) {
    final available = StockBook(store).sellableQuantity(
      companyId: company,
      warehouseId: warehouse,
      productId: id,
    );
    if (available < 0 || available > 9007199254740991) {
      throw StateError('storefront_stock_evidence_invalid');
    }
    return {
      'available_quantity': available,
      'in_stock': available > 0,
      'availability_known': true,
      'stock_source': 'local_stock_book_readonly_v1',
    };
  }
}
