import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/theme/brand_components.dart';
import 'package:app/features/accounting/default_chart_of_accounts.dart';
import 'package:app/features/accounting/local_sales_accounting.dart';
import 'package:app/features/orders/sales_aftercare.dart';
import 'package:app/features/orders/sales_aftercare_panel.dart';
import 'package:app/features/auth/auth_repository.dart';

import 'round5_routing_safety_test.dart' show OwnerSession;

void main() {
  for (final width in [390.0, 768.0, 1440.0]) {
    for (final dark in [false, true]) {
      testWidgets('aftercare real warehouse return clicks $width dark=$dark', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 1100);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
        final store = LocalEntityStore(db);
        seedDefaultChart(store, companyId: 'a');
        store.put(
          type: 'company',
          id: 'a',
          payload: {'id': 'a', 'local_only': true},
        );
        store.put(
          type: 'currency',
          id: 'YER',
          payload: {'code': 'YER', 'minor_unit': 0},
        );
        store.put(
          type: 'product',
          id: 'p',
          payload: {
            'id': 'p',
            'company_id': 'a',
            'warehouse_id': 'w',
            'stock': 10,
            'cost_price': 400,
          },
        );
        final order = {
          'id': 'o',
          'company_id': 'a',
          'warehouse_id': 'w',
          'currency': 'YER',
          'status': 'shipped',
          'payment_method': 'bank',
          'subtotal_minor': 2000,
          'delivery_fee_minor': 500,
          'total_minor': 2500,
          'items': [
            {'variantId': 'p', 'quantity': 2, 'unit_price_minor': 1000},
          ],
        };
        store.put(type: 'order', id: 'o', payload: order);
        final accounting = LocalSalesAccounting(store);
        accounting.issue(order);
        accounting.ship(order);
        final c = ProviderContainer(
          overrides: [
            localDatabaseProvider.overrideWith((ref) async => db),
            sessionProvider.overrideWith(OwnerSession.new),
          ],
        );
        await c.read(sessionProvider.future);
        c.read(selectedCompanyProvider.notifier).select('a');
        addTearDown(() {
          c.dispose();
          db.close();
        });
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: c,
            child: MaterialApp(
              theme: dark ? AppTheme.dark : AppTheme.light,
              locale: const Locale('ar'),
              supportedLocales: const [Locale('ar')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              builder: (ctx, child) => MediaQuery(
                data: MediaQuery.of(ctx).copyWith(
                  textScaler: TextScaler.linear(width == 390 ? 1.3 : 1),
                ),
                child: child!,
              ),
              home: Scaffold(
                body: Center(
                  child: ResponsiveDialogBody(
                    child: const SalesAftercarePanel(orderId: 'o'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const ValueKey('return-qty-p')), '1');
        final reason = find.byType(TextField).last;
        await tester.enterText(reason, 'إرجاع صنف حسب طلب العميل');
        Future<void> tap(Finder f) async {
          await tester.ensureVisible(f);
          await tester.pumpAndSettle();
          await tester.tap(f.hitTestable().first);
          await tester.pumpAndSettle();
        }

        await tap(find.byKey(const ValueKey('aftercare-request')));
        expect(store.list('sales_return'), hasLength(1));
        expect(accounting.invoice('a', 'o')!['balance_minor'], 2500);
        final row = store.list('sales_return').single;
        await tap(find.byKey(ValueKey('receive-${row['id']}')));
        await tap(find.text('تأكيد الاستلام'));
        expect(
          store.get('sales_return', 'a:${row['id']}')!['status'],
          'posted',
        );
        expect(accounting.invoice('a', 'o')!['balance_minor'], 1500);
        expect(tester.takeException(), isNull);
        // The same UI cannot mutate an online company's unsupported contract.
        store.put(
          type: 'company',
          id: 'a',
          payload: {'id': 'a', 'local_only': false},
        );
        await expectLater(
          c
              .read(salesAftercareProvider)
              .requestReturn(
                'o',
                operationId: 'no-online',
                quantities: {'p': 1},
                reason: 'طلب من دون عقد خادم',
              ),
          throwsStateError,
        );
        (c.read(sessionProvider.notifier) as OwnerSession).replace(
          const SessionUser(id: 'visitor', email: 'visitor', isGuest: true),
        );
        await expectLater(
          c.read(salesAftercareProvider).setDelayHours(1),
          throwsStateError,
        );
      });
    }
  }
}
