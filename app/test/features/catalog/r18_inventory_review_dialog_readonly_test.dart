import 'package:app/features/catalog/inventory_review_dialog.dart';
import 'package:app/features/catalog/inventory_review_snapshot.dart';
import 'package:app/features/catalog/inventory_attempt_barrier.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Pure component presentation with inert metadata; no DB, API or reconciliation.
void main() {
  InventoryReviewSnapshot snapshot({bool populated = true}) =>
      InventoryReviewSnapshot.project(
        actor: 'viewer',
        company: 'A',
        warehouse: 'W',
        attempts: populated
            ? [
                {
                  'company_id': 'A',
                  'warehouse_id': 'W',
                  'actor_id': 'viewer',
                  'key': 'display-own-key-0001',
                  'protocol': InventoryAttemptBarrier.protocol,
                  'status': 'review_required',
                  'base': 'secret-url-should-not-render',
                  'data': {'private': 'private-data-should-not-render'},
                },
              ]
            : [],
        movements: [],
        operations: [],
      );
  Future<void> open(
    WidgetTester t, {
    double width = 900,
    bool arabic = true,
    bool current = true,
    bool populated = true,
  }) async {
    t.view.physicalSize = Size(width, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        builder: (ctx, child) => MediaQuery(
          data: MediaQuery.of(ctx)
              .copyWith(textScaler: const TextScaler.linear(1.5)),
          child: Directionality(
            textDirection: arabic ? TextDirection.rtl : TextDirection.ltr,
            child: child!,
          ),
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => InventoryReviewDialog(
                  snapshot: snapshot(populated: populated),
                  current: current,
                  arabic: arabic,
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
  }

  for (final width in [320.0, 360.0, 480.0]) {
    testWidgets(
      'RTL read-only review at $width and 1.5 scale has no overflow',
      (t) async {
        await open(t, width: width);
        await t.scrollUntilVisible(
          find.text('display-own-key-0001'),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        expect(find.text('display-own-key-0001'), findsOneWidget);
        expect(t.takeException(), isNull);
        expect(find.byType(FilledButton), findsNothing);
        expect(find.byType(TextField), findsNothing);
        expect(
          find.textContaining('secret-url-should-not-render'),
          findsNothing,
        );
        expect(
          find.textContaining('private-data-should-not-render'),
          findsNothing,
        );
        await t.ensureVisible(find.text('إغلاق دون تغيير الحالة'));
        await t.tap(find.text('إغلاق دون تغيير الحالة'));
        await t.pumpAndSettle();
        expect(find.byType(InventoryReviewDialog), findsNothing);
        expect(t.takeException(), isNull);
      },
    );
  }
  testWidgets('context invalidation redacts snapshot immediately', (t) async {
    await open(t, current: false);
    expect(find.text('display-own-key-0001'), findsNothing);
    expect(find.textContaining('تغير السياق'), findsOneWidget);
  });
  testWidgets('empty result explicitly does not prove no original operations', (
    t,
  ) async {
    await open(t, populated: false);
    expect(
      find.textContaining('غياب التفاصيل لا يثبت غياب العمليات'),
      findsOneWidget,
    );
    expect(find.text('لا تفاصيل مصرح بعرضها في هذه اللقطة.'), findsOneWidget);
  });
  testWidgets('English read-only labels remain available', (t) async {
    await open(t, arabic: false);
    expect(find.text('Inventory attempts — read only'), findsOneWidget);
    expect(find.text('Close without changing state'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
