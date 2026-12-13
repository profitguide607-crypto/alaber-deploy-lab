import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/account/developer_contact_panel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final copied = <String>[];
  setUp(() {
    copied.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            copied.add((call.arguments as Map)['text'] as String);
          }
          return null;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });
  for (final arabic in [true, false]) {
    testWidgets('contacts preserve exact owner details, Arabic=$arabic', (
      tester,
    ) async {
      tester.view.resetPhysicalSize();
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Directionality(
              textDirection: arabic ? TextDirection.rtl : TextDirection.ltr,
              child: DeveloperContactPanel(arabic: arabic),
            ),
          ),
        ),
      );
      for (final value in [
        DeveloperContactPanel.email,
        DeveloperContactPanel.whatsapp,
        DeveloperContactPanel.contact,
      ]) {
        expect(find.text(value), findsOneWidget);
        expect(
          tester.widget<Text>(find.text(value)).textDirection,
          TextDirection.ltr,
        );
        await tester.tap(find.text(value));
        await tester.pumpAndSettle();
        expect(copied.last, value);
      }
      expect(copied, ['yemenfast1@outlook.com', '777959787', '780525269']);
      expect(find.byIcon(Icons.chat_outlined), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
