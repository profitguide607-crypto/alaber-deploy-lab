import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/features/shipping/delivery_categories.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  late LocalDatabase db;
  late LocalEntityStore store;
  setUp(() {
    db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    store = LocalEntityStore(db);
    for (final (code, minor, active) in [
      ('EUR', 2, true),
      ('SAR', 2, true),
      ('YER', 0, true),
      ('USD', 2, false),
    ]) {
      store.put(
        type: 'currency',
        id: code,
        payload: {'code': code, 'minor_unit': minor, 'is_active': active},
      );
    }
    store.put(
      type: 'company',
      id: 'y',
      payload: {'currency': 'EUR', 'functional_currency': 'YER'},
    );
    store.put(type: 'company', id: 's', payload: {'currency': 'SAR'});
    store.put(type: 'company', id: 'u', payload: {'currency': 'USD'});
  });
  tearDown(() => db.close());

  test(
    'defaults to the selected company not the first registered currency',
    () {
      final units = DeliveryCategories.activeCurrencyUnits(store);
      expect(units, {'EUR': 2, 'SAR': 2, 'YER': 0});
      expect(DeliveryCategories.editorCurrency(store, 'y', units), 'YER');
      expect(DeliveryCategories.editorCurrency(store, 's', units), 'SAR');
      expect(DeliveryCategories.editorCurrency(store, 'u', units), isNull);
      expect(
        DeliveryCategories.editorCurrency(store, 'missing', units),
        isNull,
      );
      const existing = DeliveryCategory(
        id: 'y:delivery',
        nameAr: 'Existing',
        feeMinor: 5,
        currency: 'SAR',
      );
      expect(
        DeliveryCategories.editorCurrency(
          store,
          'y',
          units,
          existing: existing,
        ),
        'SAR',
      );
    },
  );

  test('conflicting ownership is neither shown nor modified', () {
    const type = DeliveryCategories.docType;
    final conflict = {
      'id': 'conflict',
      '_company': 'y',
      'company_id': 's',
      'currency': 'SAR',
      'fee_minor': 250,
    };
    store.put(type: type, id: 'conflict', payload: conflict);
    final valid = DeliveryCategories.upsert(
      store,
      'y',
      nameAr: 'Local',
      feeMinor: 500,
      currency: 'YER',
    );
    for (final company in ['y', 's']) {
      expect(
        DeliveryCategories.list(store, company).map((c) => c.id),
        company == 'y' ? [valid.id] : isEmpty,
      );
      expect(
        () => DeliveryCategories.archive(store, company, 'conflict'),
        throwsStateError,
      );
      expect(
        () => DeliveryCategories.upsert(
          store,
          company,
          id: 'conflict',
          nameAr: 'Edited',
          feeMinor: 250,
          currency: 'SAR',
        ),
        throwsStateError,
      );
    }
    expect(store.get(type, 'conflict')?['company_id'], 's');
    expect(store.get(type, 'conflict')?['fee_minor'], 250);
  });
}
