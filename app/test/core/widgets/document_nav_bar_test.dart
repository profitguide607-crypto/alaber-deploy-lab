import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/core/widgets/document_nav_bar.dart';

/// R163: شريط تنقّل المستندات المشترك (فلسفة شاشة الكتالوج).
void main() {
  testWidgets('السابق/التالي معطّلان عند الطرفين ويُظهر رقم المستند بينهما', (
    t,
  ) async {
    int moved = -1;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DocumentNavBar(
            index: 0,
            count: 3,
            label: 'مستودع رئيسي',
            onMoved: (i) => moved = i,
          ),
        ),
      ),
    );
    IconButton prevOf(String tip) => t.widget<IconButton>(
          find.ancestor(
            of: find.byTooltip(tip),
            matching: find.byType(IconButton),
          ),
        );
    expect(find.text('مستودع رئيسي · 1 / 3'), findsOneWidget);
    final prev = prevOf('السابق');
    final next = prevOf('التالي');
    expect(prev.onPressed, isNull, reason: 'أول عنصر: السابق معطّل');
    expect(next.onPressed, isNotNull);
    await t.tap(find.byTooltip('التالي'));
    expect(moved, 1);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DocumentNavBar(
            index: 2,
            count: 3,
            label: 'مستودع رئيسي',
            onMoved: (i) => moved = i,
          ),
        ),
      ),
    );
    final last = prevOf('التالي');
    expect(last.onPressed, isNull, reason: 'آخر عنصر: التالي معطّل');
  });
}
