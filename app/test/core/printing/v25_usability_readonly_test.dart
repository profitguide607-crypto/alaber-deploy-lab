import 'dart:io';

import 'package:app/core/widgets/cart_feedback_notice.dart';
import 'package:app/core/routing/responsive_shell.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/features/accounting/chart_of_accounts_dialog.dart';
import 'package:app/features/catalog/catalog_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(CartFeedbackNotice.dismiss);
  testWidgets('cart notice replaces instead of queuing and expires quickly', (
    tester,
  ) async {
    late BuildContext owner;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (c) {
              owner = c;
              return const Text('page');
            },
          ),
        ),
      ),
    );
    CartFeedbackNotice.show(owner, 'first');
    await tester.pump();
    CartFeedbackNotice.show(owner, 'latest');
    await tester.pump();
    expect(find.text('first'), findsNothing);
    expect(find.text('latest'), findsOneWidget);
    final material = tester.widget<Material>(
      find.byKey(const ValueKey('cart-top-notice')),
    );
    expect(material.color!.a, lessThan(1));
    expect(tester.getTopLeft(find.text('latest')).dy, lessThan(150));
    await tester.pump(const Duration(milliseconds: 1300));
    expect(find.text('latest'), findsNothing);
  });
  testWidgets('cart notice cannot follow its page into another route', (
    tester,
  ) async {
    late BuildContext owner;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (c) {
              owner = c;
              return const Text('page');
            },
          ),
        ),
      ),
    );
    CartFeedbackNotice.show(owner, 'scoped');
    await tester.pump();
    Navigator.of(owner).push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('next')),
      ),
    );
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump();
    expect(find.text('scoped'), findsNothing);
  });
  testWidgets(
    'new account exposes multiple currencies without creating a ledger per code',
    (tester) async {
      Map<String, dynamic>? selection;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currenciesProvider.overrideWith(
              (ref) async => [CurrencyUnit('YER', 0), CurrencyUnit('USD', 2)],
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (c) => TextButton(
                  onPressed: () async {
                    selection = await showCreateAccountDialog(
                      c,
                      [
                        {
                          'id': 'parent',
                          'code': '1000',
                          'name_ar': 'الأصول',
                          'account_type': 'asset',
                          'is_active': 1,
                          'is_posting': 0,
                        },
                      ],
                      currencyCodes: ['YER', 'USD'],
                    );
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.textContaining('عملات الحساب'), findsOneWidget);
      await tester.tap(find.text('USD'));
      await tester.pump();
      await tester.tap(find.text('YER'));
      await tester.pump();
      expect(
        tester
            .widgetList<FilterChip>(find.byType(FilterChip))
            .where((c) => c.selected)
            .length,
        2,
      );
      expect(
        selection,
        isNull,
      ); // Pure form interaction; no DB or business posting.
    },
  );
  test('browser viewport and startup retain accessible native controls', () {
    final html = File('web/index.html').readAsStringSync(),
        js = File('web/alaber_startup.js').readAsStringSync();
    expect(html, isNot(contains('user-scalable=no')));
    expect(html, isNot(contains('maximum-scale=1')));
    expect(js, contains('Promise.race'));
    expect(js, contains('1200'));
    expect(js, isNot(contains('indexedDB.deleteDatabase')));
  });
  test(
    'desktop light colors and mobile navigation are independently scoped',
    () {
      final shell = File('lib/core/routing/responsive_shell.dart')
          .readAsStringSync();
      expect(shell, contains('unselectedLabelTextStyle'));
      expect(shell, contains('Brightness.light'));
      expect(
        AppTheme.light.navigationBarTheme.labelTextStyle!.resolve({})!.color,
        AberPalette.gold,
      );
      expect(AberBreakpoints.columns(390), 1);
      expect(AberBreakpoints.columns(1440), 4);
    },
  );
  test(
    'optional stock reason retains identity, replay and quantity guards',
    () {
      final source = File(
        'lib/features/catalog/engine/catalog_stock_adjustment.dart',
      ).readAsStringSync();
      expect(source, isNot(contains('reason.trim().length < 10')));
      expect(source, contains('expectedQuantity != beforeQuantity'));
      expect(source, contains("'actor_id': actor"));
      expect(source, contains("'before_quantity': beforeQuantity"));
      expect(source, contains('stock_adjustment_replay_requires_review'));
      expect(source, contains("store.put(type: 'inventory_adjustment'"));
    },
  );
  test('local currency registration is atomic and never merges balances', () {
    final source = File('lib/features/accounting/chart_currency_support.dart')
        .readAsStringSync();
    expect(source, contains('local.store.database.transaction'));
    expect(source, contains('supportedCurrency(normalized)'));
    expect(source, contains('currency_not_registered'));
    expect(source, contains("'supported_currencies': codes.join(',')"));
    expect(source, isNot(contains("'balance':")));
    expect(source, isNot(contains('journal_entry')));
  });
  test('admin cart passes authoritative price and never switches workspace silently', () {
    final source = File('lib/features/catalog/catalog_hub_screen.dart')
        .readAsStringSync();
    final method = source.substring(source.indexOf('Future<void> _addToCart'));
    expect(method, contains('priceMinor: p.salePrice'));
    expect(method, contains('currency: p.currency'));
    expect(method, contains('productName: p.nameAr'));
    expect(
      method,
      contains('ref.read(selectedWarehouseProvider) != _warehouseId'),
    );
    expect(method, isNot(contains('.select(')));
  });
}
