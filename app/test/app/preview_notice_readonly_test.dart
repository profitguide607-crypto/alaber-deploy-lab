import 'package:app/app/preview_notice.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'preview flag only adds visible disclosure; absent flag retains child without wrapper',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          builder: previewEnabled
              ? (_, child) => PreviewNotice(child: child!)
              : null,
          home: const Scaffold(
            body: Text('Original unchanged application child'),
          ),
        ),
      );
      expect(find.text('Original unchanged application child'), findsOneWidget);
      expect(
        find.text('نسخة معاينة غير إنتاجية'),
        previewEnabled ? findsOneWidget : findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );
  for (final width in [360.0, 390.0, 1024.0]) {
    testWidgets(
      'all gaps visible without dismissal or overflow at width $width',
      (tester) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          const MaterialApp(
            home: PreviewNotice(
              child: Scaffold(
                body: Text('Original unchanged application child'),
              ),
            ),
          ),
        );
        expect(find.text('نسخة معاينة غير إنتاجية'), findsOneWidget);
        // النسخة الجديدة: سطر واحد صغير يختفي تلقائيًا (بدون تفاصيل P0 الطويلة)
        expect(find.textContaining('P0'), findsNothing);
        expect(find.byType(Dismissible), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
