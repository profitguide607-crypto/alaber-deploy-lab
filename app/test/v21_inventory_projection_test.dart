import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/accounting/default_chart_of_accounts.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/features/catalog/inventory_local_projection.dart';
import 'package:app/features/catalog/engine/catalog_stock.dart';

void main() {
  test('inventory screen projects existing stock book without duplicating stock or companies', () {
    final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(db.close);
    final store = LocalEntityStore(db);
    seedDefaultChart(store, companyId: 'a', functionalCurrency: 'YER');
    for (final c in ['a', 'b']) {
      store.put(
        type: 'warehouse',
        id: 'w-$c',
        payload: {'id': 'w-$c', 'company_id': c, 'code': c},
      );
      store.put(
        type: 'product',
        id: 'p-$c',
        payload: {
          'id': 'p-$c',
          'company_id': c,
          'warehouse_id': 'w-$c',
          'name_ar': c,
          'stock': 10,
          'cost_price': 400,
        },
      );
    }
    StockBook(store).post(
      StockMove(
        id: 'sale',
        companyId: 'a',
        warehouseId: 'w-a',
        productId: 'p-a',
        kind: StockMoveKind.sale,
        quantity: 3,
        unitCost: 400,
        currency: 'YER',
        at: DateTime.utc(2026, 10, 30),
      ),
    );
    final projection = InventoryLocalProjection(store);
    expect(projection.valuation('a').single['units'], 7);
    expect(projection.valuation('a').single['value_minor'], 2800);
    expect(projection.valuation('b').single['units'], 10);
    expect(projection.variants('a').single['id'], 'p-a');
    expect(projection.movements('a', 'w-a').single['quantity_delta'], -3);
    expect(projection.movements('a', 'w-b'), isEmpty);
    projection.valuation('a');
    expect(store.list(StockBook.type).length, 1);
  });
}
