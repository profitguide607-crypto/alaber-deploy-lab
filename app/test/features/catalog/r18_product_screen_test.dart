import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/features/catalog/catalog_repository.dart';
import 'package:app/features/catalog/product_detail_screen.dart';
import 'package:app/features/catalog/store_components.dart';
import 'package:app/features/catalog/store_browse_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// Widget isolation only. No DB, remote service or commerce repository is used.
class _Company extends SelectedCompanyController {
  @override
  String? build() => 'presentation-company';
  @override
  void select(String? id) => state = id;
}

class _Warehouse extends SelectedWarehouseController {
  @override
  String? build() => 'presentation-warehouse';
  @override
  void select(String? id) => state = id;
}

class _Session extends SessionController {
  @override
  Future<SessionUser?> build() async => null;
}

Map<String, dynamic> detail(String slug) => {
  'id': slug,
  'name_en': 'Presentation widget only',
  'status': 'active',
  'variants': [
    {
      'id': 'first',
      'name': 'First choice',
      'price_minor': 123,
      'currency': 'USD',
      'in_stock': true,
    },
    {
      'id': 'second',
      'name': 'Second choice',
      'price_minor': 4567,
      'currency': 'JOD',
      'in_stock': true,
    },
  ],
};
Widget app(Widget child, {double scale = 1}) => ProviderScope(
  overrides: [
    selectedCompanyProvider.overrideWith(_Company.new),
    selectedWarehouseProvider.overrideWith(_Warehouse.new),
    sessionProvider.overrideWith(_Session.new),
    currenciesProvider.overrideWith(
      (ref) async => [
        const CurrencyUnit('USD', 2),
        const CurrencyUnit('JOD', 3),
      ],
    ),
    productDetailProvider.overrideWith(
      (ref, scope) async => detail(scope.slug),
    ),
  ],
  child: MaterialApp(
    theme: AppTheme.light,
    locale: const Locale('en'),
    supportedLocales: const [Locale('en'), Locale('ar')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: child,
  ),
);

void main() {
  for (final width in [320.0, 768.0, 1440.0]) {
    testWidgets(
      'real detail screen variant selection at width $width without writes',
      (tester) async {
        tester.view.physicalSize = Size(width, 1800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(app(const ProductDetailScreen(slug: 'one')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('1.23 USD'), findsWidgets);
        await tester.ensureVisible(find.text('Second choice'));
        await tester.tap(find.text('Second choice'));
        await tester.pumpAndSettle();
        expect(find.text('4.567 JOD'), findsWidgets);
        final button = tester.widget<FilledButton>(find.byType(FilledButton));
        expect(
          button.onPressed,
          isNotNull,
        ); // no click: no cart write or business operation
        expect(tester.takeException(), isNull);
      },
    );
  }
  for (final width in [320.0, 390.0, 768.0, 1440.0]) {
    testWidgets('real product card respects two-times text at width $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final columns = StoreGridLayout.columns(width);
      final tileWidth = (width - (columns - 1) * 14) / columns;
      await tester.pumpWidget(
        app(
          Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: tileWidth,
                height: StoreGridLayout.extent(width, 2),
                child: const StoreProductCard(
                  product: StoreProduct(
                    id: 'display-only',
                    slug: 'display-only',
                    sku: 'UI-ONLY',
                    nameAr: 'اختبار عرض',
                    nameEn: 'Product presentation with a long readable name',
                    currency: 'USD',
                    priceMinor: 123,
                    category: 'Category',
                    inStock: true,
                  ),
                ),
              ),
            ),
          ),
          scale: 2,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('1.23 USD'), findsOneWidget);
    });
  }
}
