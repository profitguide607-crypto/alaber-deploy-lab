import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/modules/assistant/domain/assistant_contracts.dart';
import 'package:app/modules/assistant/infrastructure/local_assistant_service.dart';
import 'package:app/modules/assistant/presentation/local_assistant_chat.dart';
import 'package:app/modules/assistant/infrastructure/assistant_appearance_store.dart';

import 'r30_assistant_chat_widget_readonly_test.dart' as fixture;

class CartService extends fixture.WidgetService {
  @override
  AssistantScope get scope => AssistantScope(
    user: 'u',
    company: 'c',
    warehouse: null,
    permissions: {'catalog:read', 'orders:read', 'screen:cart'},
  );
}

void main() {
  Future<void> mount(
    WidgetTester tester, {
    double width = 390,
    double inset = 0,
  }) async {
    tester.view.physicalSize = Size(width, 844);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          assistantAppearanceScopeProvider.overrideWithValue(null),
          localAssistantServiceProvider.overrideWith(
            (_) async => CartService(),
          ),
        ],
        child: MaterialApp(
          theme: ThemeData.dark(),
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(width, 844),
              viewInsets: EdgeInsets.only(bottom: inset),
            ),
            child: const Scaffold(
              body: LocalAssistantChat(screenPath: '/cart'),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  tearDown(() {});
  testWidgets(
    'context chips insert, never send; white chat survives dark host',
    (tester) async {
      await mount(tester);
      expect(find.text('أسئلة مقترحة • السلة'), findsOneWidget);
      await tester.tap(find.text('كيف أراجع السلة قبل تأكيد الطلب؟'));
      await tester.pump();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'كيف أراجع السلة قبل تأكيد الطلب؟',
      );
      expect(find.textContaining('المصدر: دليل الاستخدام'), findsNothing);
      expect(
        find.byWidgetPredicate((w) => w is Material && w.color == Colors.white),
        findsWidgets,
      );
      await tester.tap(find.byTooltip('إرسال'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.textContaining('المصدر: دليل الاستخدام'), findsOneWidget);
      expect(find.text('تحديث من المصدر'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    },
  );
  testWidgets(
    'personalization is opt-in with explicit disclosure and clearing',
    (tester) async {
      await mount(tester);
      await tester.tap(find.byTooltip('تفضيلات هذه الجلسة'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isFalse,
      );
      expect(find.textContaining('لا حفظ على القرص'), findsOneWidget);
      await tester.tap(find.byType(SwitchListTile));
      await tester.pump();
      await tester.tap(find.text('تطبيق للجلسة'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('مسح العرض فقط — السجل محفوظ'));
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    },
  );
  for (final width in [320.0, 390.0, 900.0]) {
    testWidgets('responsive keyboard layout $width has no overflow', (
      tester,
    ) async {
      await mount(tester, width: width, inset: 300);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }
}
