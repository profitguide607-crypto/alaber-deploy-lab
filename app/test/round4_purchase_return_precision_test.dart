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
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/features/catalog/catalog_repository.dart';
import 'package:app/features/purchasing/purchase_invoice_screen.dart';
import 'package:app/features/purchasing/purchase_posting.dart';
import 'package:app/features/purchasing/purchasing_repository.dart';

class _Owner extends SessionController {
  @override
  Future<SessionUser?> build() async => const SessionUser(
    id: 'owner',
    email: 'owner',
    isLocalAdmin: true,
    isLocalOnly: true,
  );
}

void main() {
  for (final sample in [
    ('YER', 0, '1250'),
    ('USD', 2, '12.5'),
    ('JOD', 3, '1.25'),
  ]) {
    testWidgets(
      'real return form retains cost using ${sample.$1} precision ${sample.$2}',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 1800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
        final store = LocalEntityStore(db);
        store.put(
          type: 'currency',
          id: sample.$1,
          payload: {'code': sample.$1, 'minor_unit': sample.$2},
        );
        store.put(
          type: PurchasePostingEngine.invoiceType,
          id: 'a:original',
          payload: {
            'id': 'original',
            'company_id': 'a',
            'currency': sample.$1,
            'supplier_id': 'supplier',
            'warehouse_id': 'w',
            'rate_micro': 1000000,
            'lines': [
              {
                'product_id': 'p',
                'quantity': 2,
                'unit_cost': 1250,
                'tax_bp': 1500,
              },
            ],
          },
        );
        final c = ProviderContainer(
          overrides: [
            localDatabaseProvider.overrideWith((ref) async => db),
            sessionProvider.overrideWith(_Owner.new),
            currenciesProvider.overrideWith(
              (ref) async => [CurrencyUnit(sample.$1, sample.$2)],
            ),
            purchasingPartnersProvider('a').overrideWith(
              (ref) async => [
                {'id': 'supplier', 'name_ar': 'مورد اختبار'},
              ],
            ),
            warehousesProvider('a').overrideWith(
              (ref) async => [
                const StoreWarehouse(
                  id: 'w',
                  nameAr: 'مخزن اختبار',
                  nameEn: 'Test warehouse',
                ),
              ],
            ),
            productsProvider.overrideWith(
              (ref, query) async => [
                StoreProduct(
                  id: 'p',
                  slug: 'p',
                  sku: 'P-1',
                  nameAr: 'صنف اختبار',
                  nameEn: 'Test item',
                  currency: sample.$1,
                ),
              ],
            ),
          ],
        );
        addTearDown(() {
          c.dispose();
          db.close();
        });
        await c.read(sessionProvider.future);
        c.read(selectedCompanyProvider.notifier).select('a');
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: c,
            child: MaterialApp(
              theme: AppTheme.light,
              locale: const Locale('ar'),
              supportedLocales: const [Locale('ar')],
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              home: const PurchaseInvoiceScreen(
                returnAgainstInvoiceId: 'original',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final cost = find.byWidgetPredicate(
          (w) => w is TextFormField && w.controller?.text == sample.$3,
        );
        expect(cost, findsOneWidget);
        expect(
          find.byWidgetPredicate(
            (w) => w is TextFormField && w.controller?.text == '15',
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
