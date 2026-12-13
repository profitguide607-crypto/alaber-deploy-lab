import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/features/catalog/catalog_repository.dart';
import 'package:app/features/catalog/store_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// Read-only isolated widget fixture. No database or business writes.
class _Company extends SelectedCompanyController {
  @override
  String? build() => 'first';
  @override
  void select(String? id) => state = id;
}

class _Warehouse extends SelectedWarehouseController {
  @override
  String? build() => 'warehouse';
  @override
  void select(String? id) => state = id;
}

Widget app(List<CatalogQuery> queries) => ProviderScope(
  overrides: [
    selectedCompanyProvider.overrideWith(_Company.new),
    selectedWarehouseProvider.overrideWith(_Warehouse.new),
    companiesProvider.overrideWith(
      (ref) async => [
        const StoreCompany(
          id: 'first',
          nameAr: 'الشركة الأولى',
          nameEn: 'First company',
          currency: 'USD',
        ),
        const StoreCompany(
          id: 'second',
          nameAr: 'الشركة الثانية',
          nameEn: 'Second company',
          currency: 'JOD',
        ),
      ],
    ),
    warehousesProvider.overrideWith(
      (ref, id) async => [
        const StoreWarehouse(
          id: 'warehouse',
          nameAr: 'المستودع',
          nameEn: 'Warehouse',
        ),
      ],
    ),
    currenciesProvider.overrideWith(
      (ref) async => [
        const CurrencyUnit('USD', 2),
        const CurrencyUnit('JOD', 3),
      ],
    ),
    categoriesProvider.overrideWith((ref) async => []),
    catalogBrandsProvider.overrideWith((ref) async => []),
    productsProvider.overrideWith((ref, query) async {
      queries.add(query);
      return [];
    }),
  ],
  child: MaterialApp(
    theme: AppTheme.light,
    locale: const Locale('en'),
    supportedLocales: const [Locale('en'), Locale('ar')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: const StoreScreen(),
  ),
);

void main() {
  testWidgets('real store search debounces to one scoped query', (
    tester,
  ) async {
    final queries = <CatalogQuery>[];
    await tester.pumpWidget(app(queries));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'care');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(find.byType(TextField), 'care oil');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(queries.where((q) => q.text == 'care').length, 0);
    expect(queries.last.text, 'care oil');
    expect(queries.last.companyId, 'first');
    expect(tester.takeException(), isNull);
  });
  testWidgets('filter results from old company cannot leak into new scope', (
    tester,
  ) async {
    final queries = <CatalogQuery>[];
    await tester.pumpWidget(app(queries));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byIcon(Icons.tune));
    await tester.tap(find.byIcon(Icons.tune));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(StoreScreen)),
    );
    container.read(selectedCompanyProvider.notifier).select('second');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(SwitchListTile));
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(FilledButton));
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(queries.last.companyId, 'second');
    expect(queries.last.inStockOnly, false);
    expect(tester.takeException(), isNull);
  });
}
