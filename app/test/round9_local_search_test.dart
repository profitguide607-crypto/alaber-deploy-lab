import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/features/search/local_search_service.dart';
import 'package:app/features/search/search_models.dart';
import 'package:app/features/search/search_registry.dart';

void main() {
  late LocalDatabase db;
  late LocalEntityStore store;
  late LocalSearchService service;
  void put(String type, String id, Map<String, dynamic> row, {String? scope}) {
    store.put(
      type: type,
      id: id,
      scope: scope,
      payload: {'id': id, 'company_id': 'a', ...row},
    );
  }

  SearchPage find(
    String text, {
    String? topic,
    DateTime? from,
    DateTime? to,
    String? category,
    int offset = 0,
    int limit = 30,
  }) => service.search(
    SearchRequest(
      company: 'a',
      text: text,
      topic: topic,
      from: from,
      to: to,
      category: category,
      offset: offset,
      limit: limit,
    ),
  );
  setUp(() {
    db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    store = LocalEntityStore(db);
    service = LocalSearchService(
      db,
      company: 'a',
      allowedTopics: searchSpecs.map((s) => s.topic).toSet(),
      scope: 'my-account',
    );
    put('customer', 'cash', {
      'name': 'أحمد علي',
      'phone': '778227914',
      'kind': 'cash',
      'created_at': '2026-11-01T23:59:59Z',
    });
    put('customer', 'credit', {
      'name': 'أحمد الآجل',
      'phone': '775659920',
      'kind': 'credit',
    });
    put('customer', 'foreign', {'name': 'أحمد شركة أخرى', 'company_id': 'b'});
    put('product', 'p', {
      'name_ar': 'مُستَحضر أحمد',
      'sku': 'ABC-12',
      'price_minor': 123,
      'category_id': 'cat',
      'created_at': '2026-10-31T10:00:00Z',
      'password': 'NEVER_INDEX',
    });
    put('supplier', 's', {
      'display_name': 'مورد أحمد',
      'created_at': '2026-11-01T10:00:00Z',
    });
  });
  tearDown(() => db.close());
  test('Arabic diacritics/hamza and Arabic Persian numerals normalize', () {
    expect(find('احمد', topic: 'cash-customers').items.single.id, 'cash');
    expect(find('٧٧٨٢٢', topic: 'cash-customers').items.single.id, 'cash');
    expect(find('۷۷۸۲۲', topic: 'cash-customers').items.single.id, 'cash');
    expect(find('مستحضر احمد', topic: 'products').total, 1);
  });
  test('context is strict cash != credit != suppliers != products', () {
    expect(find('احمد', topic: 'cash-customers').total, 1);
    expect(find('احمد', topic: 'credit-customers').total, 1);
    expect(find('احمد', topic: 'suppliers').items.single.id, 's');
    expect(find('احمد', topic: 'products').items.single.id, 'p');
    expect(find('احمد').total, 4);
  });
  test('company boundary, authorization and credentials fail closed', () {
    expect(find('شركة أخرى').total, 0);
    expect(find('NEVER_INDEX').total, 0);
    expect(find('ABC').items.single.values.containsKey('password'), false);
    final denied = LocalSearchService(
      db,
      company: 'a',
      allowedTopics: {'products'},
    );
    expect(
      () =>
          denied.search(const SearchRequest(company: 'a', topic: 'customers')),
      throwsStateError,
    );
    expect(
      () => service.search(const SearchRequest(company: 'b')),
      throwsStateError,
    );
    expect(() => find('x', topic: 'session_user'), throwsArgumentError);
  });
  test(
    'inclusive UTC dates exclude undated rows and validate reversed ranges',
    () {
      expect(
        find(
          'احمد',
          from: DateTime(2026, 11, 1),
          to: DateTime(2026, 11, 1),
        ).total,
        2,
      );
      expect(find('احمد', to: DateTime(2026, 10, 31)).items.single.id, 'p');
      expect(
        () => find('', from: DateTime(2026, 11, 2), to: DateTime(2026, 11, 1)),
        throwsArgumentError,
      );
    },
  );
  test('category, pagination and literal wildcard/injection text', () {
    expect(find('', topic: 'products', category: 'cat').total, 1);
    expect(find('', topic: 'products', category: 'other').total, 0);
    expect(find('', limit: 1, offset: 1).items.length, 1);
    expect(find("%' OR 1=1 --").total, 0);
    expect(find('%').total, 0);
    expect(() => find('', limit: 0), throwsArgumentError);
    expect(() => find('x' * 121), throwsArgumentError);
  });
  test('read-through index observes edits deletions company moves and inactive rows', () {
    expect(find('ABC', topic: 'products').total, 1);
    put('product', 'p', {'name_ar': 'جديد', 'sku': 'NEW-77'});
    expect(find('ABC', topic: 'products').total, 0);
    expect(find('NEW', topic: 'products').total, 1);
    put('product', 'p', {
      'name_ar': 'جديد',
      'sku': 'NEW-77',
      'is_active': false,
    });
    expect(find('NEW', topic: 'products').total, 0);
    put('product', 'p', {
      'name_ar': 'جديد',
      'sku': 'NEW-77',
      'company_id': 'b',
    });
    expect(find('NEW', topic: 'products').total, 0);
    put('product', 'p', {'name_ar': 'موجود', 'sku': 'ALIVE'});
    expect(find('ALIVE').total, 1);
    store.remove('product', 'p', operationId: 'del1');
    expect(find('ALIVE').total, 0);
  });
  test('account scopes never expose another session records', () {
    put('order', 'mine', {'order_number': 'MY-1'}, scope: 'my-account');
    put('order', 'other', {
      'order_number': 'OTHER-1',
    }, scope: 'another-account');
    expect(find('MY', topic: 'orders').total, 1);
    expect(find('OTHER', topic: 'orders').total, 0);
  });
  test('read-only search never changes invoices or synchronization queue', () {
    final before = db.pendingSyncOperations();
    find('احمد');
    find('ABC');
    find('', topic: 'receipts');
    expect(db.pendingSyncOperations().length, before.length);
  });
  test('fresh permission revocation immediately stops cached hits', () {
    var allowed = true;
    final protected = LocalSearchService(
      db,
      company: 'a',
      allowedTopics: {'products'},
      canRead: (_) => allowed,
    );
    expect(
      protected.search(const SearchRequest(company: 'a', text: 'ABC')).total,
      1,
    );
    allowed = false;
    expect(
      protected.search(const SearchRequest(company: 'a', text: 'ABC')).total,
      0,
    );
    expect(
      () => protected.search(
        const SearchRequest(company: 'a', topic: 'products'),
      ),
      throwsStateError,
    );
  });
  test('warm local index handles 2000 records without changing data', () {
    db.transaction(() {
      for (var i = 0; i < 2000; i++) {
        put('product', 'perf-$i', {'name_ar': 'Product $i', 'sku': 'PERF-$i'});
      }
    });
    final first = find('PERF', topic: 'products', limit: 10);
    expect(first.total, 2000);
    expect(first.items.length, 10);
    expect(find('PERF-1999', topic: 'products').items.single.id, 'perf-1999');
  });
}
