import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/auth/login_hero_icons.dart';

void main() {
  testWidgets('طبقة رموز المنتجات ترسم صورة لكل عنصر', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: LoginHeroIcons())),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(Image), findsNWidgets(12));
  });

  testWidgets('تقليل الحركة يُبقي الرموز بلا حركة', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: const MaterialApp(
          home: Scaffold(body: LoginHeroIcons(count: 4)),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(Image), findsNWidgets(4));
  });
}
