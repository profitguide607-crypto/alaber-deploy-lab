import 'dart:async';

import 'package:app/features/account/sales_tax_rule_dialog.dart';
import 'package:app/features/reports/cost_center_admin_dialogs.dart';
import 'package:app/core/widgets/awaited_metadata_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> open(
    WidgetTester t,
    bool tax,
    Future<void> Function(Map<String, dynamic>) save, {
    double width = 900,
    bool Function()? current,
  }) async {
    t.view.physicalSize = Size(width, 1700);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        builder: (_, child) =>
            Directionality(textDirection: TextDirection.rtl, child: child!),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () {
                if (tax) {
                  showSalesTaxRuleDialog(
                    context,
                    [
                      {
                        'id': 'display-liability',
                        'code': 'DISPLAY',
                        'name_ar': 'Display',
                        'account_type': 'liability',
                        'is_posting': true,
                        'is_active': true,
                      },
                    ],
                    isCurrent: current ?? () => true,
                    onSave: save,
                  );
                } else {
                  showCostCenterDialog(
                    context,
                    [],
                    isCurrent: current ?? () => true,
                    onSave: save,
                  );
                }
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
  }

  Future<void> fill(WidgetTester t, bool tax, {String rate = '1.25'}) async {
    final fields = find.byType(TextFormField);
    await t.enterText(fields.at(0), tax ? 'DISPLAY_TAX' : 'CC');
    await t.enterText(fields.at(1), 'Display Arabic');
    await t.enterText(fields.at(2), 'Display English');
    if (tax) {
      await t.enterText(fields.at(3), rate);
      await t.enterText(fields.at(4), 'Original reference');
      await t.tap(find.byType(DropdownButtonFormField<String>).at(2));
      await t.pumpAndSettle();
      await t.tap(find.text('DISPLAY · Display').last);
      await t.pumpAndSettle();
    }
  }

  for (final tax in [true, false]) {
    final name = tax ? 'tax' : 'cost';
    final save = tax ? 'حفظ مسودة فقط' : 'Save';
    testWidgets('$name draft waits for callback without double submission', (
      t,
    ) async {
      final done = Completer<void>();
      var calls = 0;
      Map<String, dynamic>? body;
      await open(t, tax, (data) {
        calls++;
        body = data;
        return done.future;
      });
      await fill(t, tax);
      await t.tap(find.text(save));
      await t.tap(find.text(save));
      await t.pump();
      expect(calls, 1);
      expect(find.byType(AwaitedMetadataDialog), findsOneWidget);
      if (tax) {
        expect(body!['approvalStatus'], 'draft');
        expect(body!['scope'], 'sales');
        expect(body!['rateBps'], 125);
      }
      done.complete();
      await t.pumpAndSettle();
      expect(find.byType(AwaitedMetadataDialog), findsNothing);
    });
    testWidgets('$name invalid draft does not reach callback', (t) async {
      var calls = 0;
      await open(t, tax, (_) async {
        calls++;
      });
      await t.tap(find.text(save));
      await t.pump();
      expect(calls, 0);
    });
    testWidgets('$name failure keeps inputs and blocks fresh submit', (
      t,
    ) async {
      await open(t, tax, (_) async {
        throw StateError('RAW');
      });
      await fill(t, tax);
      await t.tap(find.text(save));
      await t.pumpAndSettle();
      expect(find.text('Display English'), findsOneWidget);
      expect(find.textContaining('لم يُتحقق'), findsOneWidget);
      expect(
        t.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
    });
    testWidgets('$name stale context prevents callback', (t) async {
      var calls = 0;
      await open(t, tax, (_) async {
        calls++;
      }, current: () => false);
      await fill(t, tax);
      await t.tap(find.text(save));
      await t.pump();
      expect(calls, 0);
    });
    testWidgets('$name 360px RTL layout has no overflow', (t) async {
      await open(t, tax, (_) async {}, width: 360);
      expect(t.takeException(), isNull);
    });
  }
  testWidgets('standard tax rate is blank until explicitly entered', (t) async {
    await open(t, true, (_) async {});
    expect(
      t
          .widget<TextFormField>(find.byType(TextFormField).at(3))
          .controller!
          .text,
      isEmpty,
    );
  });
  testWidgets('fractional rate with excessive precision cannot save', (
    t,
  ) async {
    var calls = 0;
    await open(t, true, (_) async {
      calls++;
    });
    await fill(t, true, rate: '1.234');
    await t.tap(find.text('حفظ مسودة فقط'));
    await t.pump();
    expect(calls, 0);
  });
}
