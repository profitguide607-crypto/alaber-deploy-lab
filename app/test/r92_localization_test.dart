// R92 / LEGACY-R23-PRODUCT-COPY — localization + warehouse-hint contract.
import 'dart:io';
import 'dart:ui';

import 'package:app/core/localization/app_strings.dart';
import 'package:flutter_test/flutter_test.dart';

String read(String p) => File(p).readAsStringSync();

void main() {
  test('AR/EN parity for 20 sampled localization keys', () {
    final src = read('lib/core/localization/app_strings.dart');
    final all = RegExp(r"_t\(\s*'([^']*)'\s*,\s*'([^']*)'\s*\)")
        .allMatches(src)
        .toList();
    expect(
      all.length,
      greaterThan(200),
      reason: 'localization table unexpectedly small',
    );
    final step = all.length ~/ 20;
    for (var i = 0; i < 20; i++) {
      final m = all[i * step];
      expect(m.group(1)!.trim(), isNotEmpty, reason: 'sample $i: empty AR');
      expect(m.group(2)!.trim(), isNotEmpty, reason: 'sample $i: empty EN');
      expect(
        m.group(1),
        isNot(m.group(2)),
        reason: 'sample $i: EN identical to AR',
      );
    }
  });

  test('new warehouse hint keys exist in AR and EN', () {
    const ar = AppStrings(Locale('ar'));
    const en = AppStrings(Locale('en'));
    for (final (labelAr, labelEn) in [
      (ar.stockQuantityHint, en.stockQuantityHint),
      (ar.stockReferenceHint, en.stockReferenceHint),
      (ar.unitCostHint, en.unitCostHint),
      (ar.stockVariantSearchHint, en.stockVariantSearchHint),
      (ar.warehouseNameHint, en.warehouseNameHint),
      (ar.amountHint, en.amountHint),
    ]) {
      expect(labelAr, matches(RegExp(r'[؀-ۿ]')));
      expect(labelEn, matches(RegExp(r'[a-zA-Z]')));
      expect(labelEn, isNot(matches(RegExp(r'[؀-ۿ]'))));
    }
  });

  test('warehouse screens hint inside fields, never below them', () {
    final dlg = read('lib/features/catalog/inventory_movement_dialog.dart');
    expect(
      RegExp(r'hintText:\s*context\.strings\.').allMatches(dlg).length,
      greaterThanOrEqualTo(4),
      reason: 'receipt/issue/transfer/count hints missing',
    );
    expect(
      dlg.contains('helperText'),
      isFalse,
      reason: 'external field text remains',
    );
    final admin = read('lib/features/catalog/inventory_admin_screen.dart');
    expect(
      admin.contains('hintText: context.strings.warehouseNameHint'),
      isTrue,
    );
  });

  test('no Arabic literal hardcoded into a warehouse hint', () {
    for (final p in [
      'lib/features/catalog/inventory_movement_dialog.dart',
      'lib/features/catalog/inventory_admin_screen.dart',
    ]) {
      expect(
        RegExp(r"hintText:\s*'[\u0600-\u06FF]").hasMatch(read(p)),
        isFalse,
        reason: '$p hardcodes Arabic in hintText',
      );
    }
  });

  test('other-category empty states are one sentence', () {
    final hub = read('lib/features/reports/reports_hub_screen.dart');
    expect(hub.contains('لا نتائج للعرض.'), isTrue);
    expect(hub.contains('اختر نوع التقرير والفترة والعملة'), isFalse);
    final storeReports = read(
      'lib/features/store_engine/store_reports_screen.dart',
    );
    expect(storeReports.contains('اختر شركة من أعلى الشاشة'), isFalse);
  });
}
