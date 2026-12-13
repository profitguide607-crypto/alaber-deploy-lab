import 'package:app/core/routing/responsive_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:app/core/sync/sync_engine.dart';
import 'package:app/core/sync/sync_providers.dart';

Widget _app(
  double width,
  Locale locale, {
  List<int> visibleIndexes = const [0, 1, 2, 3, 4],
  ValueChanged<int>? onSelect,
  bool signedIn = false,
  bool networkAllowed = false,
}) => ProviderScope(
  overrides: [
    syncRuntimeProvider.overrideWithValue(
      SyncRuntime(
        const AsyncLoading<SyncEngine>(),
        signedIn: signedIn,
        networkAllowed: networkAllowed,
        wifiOnly: false,
      ),
    ),
  ],
  child: MaterialApp(
    locale: locale,
    supportedLocales: const [Locale('ar'), Locale('en')],
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: ResponsiveShell(
      selectedIndex: 0,
      visibleDestinationIndexes: visibleIndexes,
      onSelect: onSelect ?? (_) {},
      child: const Center(child: Text('Content')),
    ),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final width in [360.0, 600.0, 1024.0, 1440.0]) {
    testWidgets(
      'responsive navigation renders without overflow at ${width.toInt()}dp',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 900);
        await tester.pumpWidget(_app(width, const Locale('ar')));
        await tester.pumpAndSettle();
        expect(find.text('Content'), findsOneWidget);
        expect(tester.takeException(), isNull);
        if (width < AberBreakpoints.tablet) {
          expect(find.byType(NavigationBar), findsOneWidget);
        } else {
          expect(find.byType(NavigationRail), findsOneWidget);
        }
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      },
    );
  }

  testWidgets('locale determines direction and translated navigation labels', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    await tester.pumpWidget(_app(400, const Locale('ar')));
    expect(find.text('الرئيسية'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.byType(NavigationBar))),
      TextDirection.rtl,
    );
    await tester.pumpWidget(_app(400, const Locale('en')));
    expect(find.text('Home'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.byType(NavigationBar))),
      TextDirection.ltr,
    );
    tester.view.resetPhysicalSize();
  });

  test('grid breakpoints adapt from one to four columns', () {
    expect(AberBreakpoints.columns(360), 1);
    expect(AberBreakpoints.columns(600), 2);
    expect(AberBreakpoints.columns(1024), 4);
    expect(AberBreakpoints.columns(1440), 4);
  });

  testWidgets(
    'hidden screens are absent and visible destinations keep their canonical index',
    (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      var selected = -1;
      await tester.pumpWidget(
        _app(
          400,
          const Locale('en'),
          visibleIndexes: const [0, 4],
          onSelect: (index) => selected = index,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Account'), findsOneWidget);
      expect(find.text('Cart'), findsNothing);
      expect(find.text('Categories'), findsNothing);
      expect(find.text('Orders'), findsNothing);
      await tester.tap(find.text('Account'));
      expect(selected, 4);
      expect(tester.takeException(), isNull);
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    },
  );

  testWidgets('eligible destinations include Home, Cart, and Account', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    var selected = -1;
    await tester.pumpWidget(
      _app(
        400,
        const Locale('en'),
        visibleIndexes: const [0, 3, 4],
        onSelect: (index) => selected = index,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Cart'), findsOneWidget);
    expect(find.text('Account'), findsOneWidget);
    await tester.tap(find.text('Cart'));
    expect(selected, 3);
    expect(tester.takeException(), isNull);
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets(
    'offline runtime is retained without the retired global status row',
    (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      await tester.pumpWidget(
        _app(400, const Locale('ar'), signedIn: true, networkAllowed: false),
      );
      await tester.pumpAndSettle();

      // Baseline b34 intentionally retired the global status row; the runtime
      // remains owned by the shell. Do not reintroduce an obstructing banner.
      expect(find.text('محلي / دون اتصال'), findsNothing);
      expect(find.text('Content'), findsOneWidget);
      expect(find.text('تعذرت المزامنة'), findsNothing);
      expect(find.byType(MaterialBanner), findsNothing);
      final statusDots = tester
          .widgetList<DecoratedBox>(find.byType(DecoratedBox))
          .where((box) {
            final decoration = box.decoration;
            return decoration is BoxDecoration &&
                decoration.color == Colors.brown;
          });
      expect(statusDots, isEmpty);
      expect(tester.takeException(), isNull);
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    },
  );
}
