import 'package:app/core/widgets/header_tools.dart';
import 'package:app/features/auth/login_backdrop.dart';
import 'package:app/features/auth/login_hero_icons.dart';
import 'package:app/features/catalog/catalog_categories_screen.dart';
import 'package:app/features/catalog/catalog_repository.dart';
import 'package:app/features/cart/checkout_saved_address_picker.dart';
import 'package:app/features/cart/commerce_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Inert values/widgets only: no DB, API, product save, shipment or financial act.
void main() {
  const first = CatalogCategory(
    id: 'inert-a',
    slug: 'real-category-a',
    nameAr: 'تصنيف محفوظ',
    nameEn: 'Stored category',
  );
  const second = CatalogCategory(
    id: 'inert-b',
    slug: 'real-category-b',
    nameAr: 'تصنيف آخر',
    nameEn: 'Another category',
  );
  CustomerAddress address(String id, {bool pending = false}) => CustomerAddress(
    id: id,
    recipient: 'اسم للعرض',
    city: 'منطقة للعرض',
    addressLine: 'عنوان للعرض فقط',
    phone: 'value-only',
    countryCode: 'XX',
    isPending: pending,
  );
  Widget host(Widget body, {double scale = 1}) => MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(scale)),
      child: Directionality(textDirection: TextDirection.rtl, child: child!),
    ),
    home: Scaffold(body: body),
  );

  test(
    'unknown engine never displays green',
    () => expect(
      syncLampState(
        ready: false,
        network: true,
        failed: false,
        running: false,
        pending: 0,
      ),
      SyncLampState.unavailable,
    ),
  );
  test(
    'offline never displays green',
    () => expect(
      syncLampState(
        ready: true,
        network: false,
        failed: false,
        running: false,
        pending: 0,
      ),
      SyncLampState.offline,
    ),
  );
  test('failed sync is red', () {
    final state = syncLampState(
      ready: true,
      network: true,
      failed: true,
      running: false,
      pending: 0,
    );
    expect(state, SyncLampState.failed);
    expect(syncLampColor(state), Colors.red);
  });
  test(
    'running sync is distinct from settled',
    () => expect(
      syncLampState(
        ready: true,
        network: true,
        failed: false,
        running: true,
        pending: 0,
      ),
      SyncLampState.running,
    ),
  );
  test('unsettled operations are amber not green', () {
    final state = syncLampState(
      ready: true,
      network: true,
      failed: false,
      running: false,
      pending: 2,
    );
    expect(state, SyncLampState.pending);
    expect(syncLampColor(state), Colors.orange);
  });
  test('only known online idle empty queue is green', () {
    final state = syncLampState(
      ready: true,
      network: true,
      failed: false,
      running: false,
      pending: 0,
    );
    expect(state, SyncLampState.current);
    expect(syncLampColor(state), Colors.green);
  });
  testWidgets('neutral login contains no product image or image asset', (
    t,
  ) async {
    await t.pumpWidget(
      host(
        const Stack(
          children: [
            Positioned.fill(child: LoginBackdrop()),
            LoginHeroIcons(),
          ],
        ),
      ),
    );
    expect(find.byType(Image), findsNothing);
    expect(find.byType(LoginBackdrop), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets('empty real categories do not invent starter types', (t) async {
    await t.pumpWidget(
      host(
        CategoryCatalogList(
          items: const [],
          query: '',
          onSelected: (_) => fail('empty selection'),
        ),
      ),
    );
    expect(find.text('مواد غذائية'), findsNothing);
    expect(find.text('إلكترونيات'), findsNothing);
    expect(find.byType(ListTile), findsNothing);
  });
  testWidgets('category callback passes original ID and actual store slug', (
    t,
  ) async {
    CatalogCategory? chosen;
    await t.pumpWidget(
      host(
        CategoryCatalogList(
          items: const [first, second],
          query: '',
          onSelected: (c) => chosen = c,
        ),
      ),
    );
    await t.tap(find.byType(ListTile).first);
    expect(chosen?.id, first.id);
    expect(chosen?.slug, first.slug);
  });
  testWidgets('query filters actual stored names without creating categories', (
    t,
  ) async {
    await t.pumpWidget(
      host(
        CategoryCatalogList(
          items: const [first, second],
          query: 'Another',
          onSelected: (_) {},
        ),
      ),
    );
    expect(find.byType(ListTile), findsOneWidget);
  });
  testWidgets('busy category list cannot trigger navigation', (t) async {
    await t.pumpWidget(
      host(
        CategoryCatalogList(
          items: const [first],
          query: '',
          enabled: false,
          onSelected: (_) => fail('busy action'),
        ),
      ),
    );
    expect(t.widget<ListTile>(find.byType(ListTile)).onTap, isNull);
  });
  test('saved address is same ID used for server checkout', () {
    final a = address('stored');
    expect(usableCheckoutAddress([a], 'stored', online: true), same(a));
  });
  test(
    'pending address forbidden for remote order',
    () => expect(
      usableCheckoutAddress(
        [address('stored', pending: true)],
        'stored',
        online: true,
      ),
      isNull,
    ),
  );
  test(
    'local saved address remains usable without network',
    () => expect(
      usableCheckoutAddress([address('stored')], 'stored', online: false)?.id,
      'stored',
    ),
  );
  test(
    'missing address cannot be replaced by first available one',
    () => expect(
      usableCheckoutAddress([address('stored')], 'missing', online: false),
      isNull,
    ),
  );
  test(
    'duplicate address identity fails closed',
    () => expect(
      usableCheckoutAddress(
        [address('stored'), address('stored')],
        'stored',
        online: true,
      ),
      isNull,
    ),
  );
  test(
    'absent selection stays absent',
    () => expect(
      usableCheckoutAddress([address('stored')], null, online: false),
      isNull,
    ),
  );

  for (final width in [320.0, 360.0, 480.0]) {
    testWidgets('real categories RTL $width at 1.5x fit without fake data', (
      t,
    ) async {
      t.view.physicalSize = Size(width, 1200);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(
        host(
          CategoryCatalogList(
            items: const [first, second],
            query: '',
            onSelected: (_) {},
          ),
          scale: 1.5,
        ),
      );
      expect(find.byType(ListTile), findsNWidgets(2));
      expect(t.takeException(), isNull);
    });
    testWidgets(
      'saved address picker RTL $width fits and preserves pending state',
      (t) async {
        t.view.physicalSize = Size(width, 1200);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        await t.pumpWidget(
          host(
            Padding(
              padding: const EdgeInsets.all(16),
              child: CheckoutSavedAddressPicker(
                addresses: [address('one'), address('pending', pending: true)],
                selected: 'one',
                online: true,
                enabled: false,
                onSelected: (_) => fail('disabled picker'),
              ),
            ),
            scale: 1.5,
          ),
        );
        expect(
          t
              .widget<DropdownButtonFormField<String>>(
                find.byType(DropdownButtonFormField<String>),
              )
              .onChanged,
          isNull,
        );
        expect(t.takeException(), isNull);
      },
    );
  }
}
