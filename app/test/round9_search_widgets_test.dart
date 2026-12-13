import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/features/search/local_search_service.dart';
import 'package:app/features/search/search_field.dart';
import 'package:app/features/search/search_select.dart';
import 'package:app/features/search/search_screen.dart';
import 'package:app/features/search/search_providers.dart';
import 'package:app/core/routing/app_preferences.dart';

class _Company extends SelectedCompanyController {
  @override
  String? build() => 'a';
}

class _Network extends NetworkSettingsController {
  @override
  NetworkSettings build() => const NetworkSettings.defaults();
}

void main() {
  late LocalDatabase db;
  late LocalSearchService service;
  const allowedTopics = {'cash-customers', 'products'};
  setUp(() {
    db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    final store = LocalEntityStore(db);
    store.put(
      type: 'customer',
      id: 'c1',
      payload: {
        'id': 'c1',
        'company_id': 'a',
        'name': 'Cash customer',
        'phone': '778227914',
        'kind': 'cash',
      },
    );
    store.put(
      type: 'customer',
      id: 'c2',
      payload: {
        'id': 'c2',
        'company_id': 'a',
        'name': 'Credit customer',
        'phone': '775000000',
        'kind': 'credit',
      },
    );
    store.put(
      type: 'product',
      id: 'p1',
      payload: {
        'id': 'p1',
        'company_id': 'a',
        'name_ar': 'Product one',
        'sku': 'SKU1',
      },
    );
    service = LocalSearchService(
      db,
      company: 'a',
      allowedTopics: allowedTopics,
      canRead: allowedTopics.contains,
    );
  });
  tearDown(() => db.close());
  Widget host(Widget child, {double scale = 1}) => ProviderScope(
    overrides: [
      selectedCompanyProvider.overrideWith(_Company.new),
      networkSettingsProvider.overrideWith(_Network.new),
      localDatabaseProvider.overrideWith((ref) async => db),
      localSearchProvider.overrideWith((ref) async => service),
    ],
    child: MaterialApp(
      builder: (context, widget) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: widget!,
      ),
      home: Scaffold(
        body: Padding(padding: const EdgeInsets.all(16), child: child),
      ),
    ),
  );

  testWidgets(
    'debounced contextual suggestions select a real record and preserve phone',
    (tester) async {
      final text = TextEditingController();
      addTearDown(text.dispose);
      String? selected;
      await tester.pumpWidget(
        host(
          SearchField(
            topic: 'cash-customers',
            label: 'Phone',
            controller: text,
            valueOf: (hit) => hit.values['phone'] ?? '',
            onSelected: (hit) => selected = hit.id,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), '778');
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Cash customer'), findsNothing);
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();
      expect(find.text('Cash customer'), findsOneWidget);
      expect(find.text('Credit customer'), findsNothing);
      await tester.tap(find.text('Cash customer'));
      await tester.pumpAndSettle();
      expect(selected, 'c1');
      expect(text.text, '778227914');
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );
  testWidgets(
    'magnifier opens separate locked contextual screen and returns result',
    (tester) async {
      final text = TextEditingController();
      addTearDown(text.dispose);
      await tester.pumpWidget(
        host(
          SearchField(topic: 'products', label: 'Product', controller: text),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('بحث Product'));
      await tester.pumpAndSettle();
      expect(find.byType(SearchScreen), findsOneWidget);
      expect(find.text('Product one'), findsOneWidget);
      await tester.tap(find.text('Product one'));
      await tester.pumpAndSettle();
      expect(text.text, 'Product one');
      expect(find.byType(SearchScreen), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('rapid input, clear and disposal cancel pending suggestions', (
    tester,
  ) async {
    final text = TextEditingController();
    addTearDown(text.dispose);
    await tester.pumpWidget(
      host(SearchField(topic: 'products', label: 'Product', controller: text)),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Pro');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(find.byType(TextFormField), '');
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Product one'), findsNothing);
    await tester.enterText(find.byType(TextFormField), 'SKU');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  });
  testWidgets('SearchSelect never commits free text as an ID', (tester) async {
    String? selected = 'p1';
    await tester.pumpWidget(
      host(
        SearchSelect(
          topic: 'products',
          label: 'Product',
          value: 'p1',
          choices: const [SearchChoice('p1', 'Product one')],
          onChanged: (id) => selected = id,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Unknown');
    await tester.pumpAndSettle();
    expect(selected, isNull);
    await tester.pumpWidget(const SizedBox());
  });
  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('global search fits width $width with 130% text', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        host(const SearchScreen(initialTopic: 'products'), scale: 1.3),
      );
      await tester.pumpAndSettle();
      expect(find.text('Product one'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
