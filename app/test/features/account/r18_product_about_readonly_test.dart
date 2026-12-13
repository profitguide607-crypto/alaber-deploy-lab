import 'package:app/features/account/product_about_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

// Pure display tests. No authentication, licensing state, database or network.
void main() {
  Widget host({bool arabic = true, double scale = 1}) => MaterialApp(
    locale: Locale(arabic ? 'ar' : 'en'),
    supportedLocales: const [Locale('ar'), Locale('en')],
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: const ProductAboutScreen(),
  );
  testWidgets('requested attribution appears only as display identity', (
    t,
  ) async {
    await t.pumpWidget(host());
    await t.pumpAndSettle();
    expect(find.text('Yemen fast B2B'), findsOneWidget);
    expect(find.text('الإصدار 3.1'), findsOneWidget);
    expect(find.text(ProductIdentity.rightsAr), findsOneWidget);
    expect(find.text(ProductIdentity.publisher), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(t.takeException(), isNull);
  });
  testWidgets('about does not fabricate active trial or official certificate', (
    t,
  ) async {
    await t.pumpWidget(host());
    await t.pumpAndSettle();
    for (final text in [
      'رخصة مفعلة',
      '30 يومًا متبقية',
      'توقيع رسمي',
      'API',
      'SQL',
      'debug',
      'keystore',
    ]) {
      expect(find.textContaining(text), findsNothing);
    }
    expect(t.takeException(), isNull);
  });
  testWidgets(
    'third-party license notices open through framework attribution page',
    (t) async {
      await t.pumpWidget(host(arabic: false));
      await t.pumpAndSettle();
      final notice = find.widgetWithText(TextButton, 'License notices');
      await t.ensureVisible(notice);
      await t.pumpAndSettle();
      await t.tap(notice.hitTestable());
      await t.pumpAndSettle();
      expect(find.byType(LicensePage), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  for (final arabic in [true, false]) {
    for (final width in [320.0, 390.0, 800.0]) {
      testWidgets(
        'about Arabic=$arabic width=$width at 1.5x does not overflow',
        (t) async {
          t.view.physicalSize = Size(width, 844);
          t.view.devicePixelRatio = 1;
          addTearDown(t.view.resetPhysicalSize);
          addTearDown(t.view.resetDevicePixelRatio);
          await t.pumpWidget(host(arabic: arabic, scale: 1.5));
          await t.pumpAndSettle();
          await t.drag(find.byType(ListView), const Offset(0, -500));
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
        },
      );
    }
  }
}
