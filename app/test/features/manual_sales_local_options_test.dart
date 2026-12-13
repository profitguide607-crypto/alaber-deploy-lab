import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/accounting/manual_sales_repository.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

class _Session extends SessionController {
  _Session(this.user);
  final SessionUser user;

  @override
  Future<SessionUser?> build() async => user;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const owner = SessionUser(
    id: 'owner',
    email: 'owner',
    isLocalAdmin: true,
    isLocalOnly: true,
  );
  const restricted = SessionUser(
    id: 'operator',
    email: 'operator',
    isLocalOnly: true,
  );
  late LocalDatabase db;
  late LocalEntityStore store;
  ProviderContainer container(SessionUser user) => ProviderContainer(
    overrides: [
      localDatabaseProvider.overrideWith((ref) async => db),
      sessionProvider.overrideWith(() => _Session(user)),
      dioProvider.overrideWith(
        (ref) => throw StateError('unexpected network access'),
      ),
    ],
  );

  setUp(() {
    db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    store = LocalEntityStore(db);
    void put(String type, String id, Map<String, Object?> data) =>
        store.put(type: type, id: id, payload: {'id': id, ...data});
    put('company', 'A', {'local_only': true, 'functional_currency': 'SAR'});
    put('warehouse', 'open', {'company_id': 'A'});
    put('warehouse', 'closed', {'company_id': 'A', 'is_active': 0});
    put('warehouse', 'foreign', {'company_id': 'B'});
    put('product', 'p1', {
      'company_id': 'A',
      'status': 'active',
      'variants': [
        {'id': 'v1', 'sku': 'V1', 'price_minor': 150},
        {'id': 'v2', 'company_id': 'B'},
        {'id': 'v3', 'is_active': false},
      ],
    });
    put('product', 'p2', {'company_id': 'B', 'status': 'active'});
    put('product', 'p3', {'company_id': 'A', 'status': 'draft'});
    put('product', 'engine-published', {
      'company_id': 'A',
      'published': true,
      'price_minor': 275,
    });
    put('product', 'engine-hidden', {'company_id': 'A', 'published': false});
    put('product', 'engine-draft', {
      'company_id': 'A',
      'status': 'draft',
      'published': true,
    });
  });
  tearDown(() => db.close());

  test(
    'uses local options without network and excludes foreign or inactive data',
    () async {
      final c = container(owner);
      addTearDown(c.dispose);
      final result = await c.read(manualSalesRepositoryProvider).options('A');
      expect((result['warehouses'] as List).map((row) => row['id']), ['open']);
      final variants = {
        for (final row in result['variants'] as List) row['variant_id']: row,
      };
      expect(variants.keys, unorderedEquals(['v1', 'engine-published']));
      expect(variants['engine-published']['unit_price_minor'], 275);
      final variant = variants['v1'];
      expect(variant['variant_id'], 'v1');
      expect(variant['unit_price_minor'], 150);
      expect(variant['currency'], 'SAR');
    },
  );

  test('rejects local options without owner authority', () async {
    final c = container(restricted);
    addTearDown(c.dispose);
    await expectLater(
      c.read(manualSalesRepositoryProvider).options('A'),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          'manual_sales_local_scope_unverified',
        ),
      ),
    );
  });
}
