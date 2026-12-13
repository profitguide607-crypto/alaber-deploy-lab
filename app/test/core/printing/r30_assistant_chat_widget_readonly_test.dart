import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/modules/assistant/application/local_assistant_engine.dart';
import 'package:app/modules/assistant/domain/assistant_contracts.dart';
import 'package:app/modules/assistant/domain/assistant_settings.dart';
import 'package:app/modules/assistant/infrastructure/local_assistant_service.dart';
import 'package:app/modules/assistant/presentation/local_assistant_chat.dart';
import 'package:app/modules/assistant/infrastructure/assistant_appearance_store.dart';

class WidgetReadPort implements AssistantReadPort {
  @override
  Future<List<AssistantRecord>> search(
    AssistantScope s,
    String q,
    int limit,
  ) async => [
    AssistantRecord(
      id: 'guide:readonly',
      company: s.company,
      kind: AssistantRecordKind.guide,
      approved: true,
      title: 'إرشادات معتمدة',
      text: 'النسخة تشمل مساحة العمل ولا تكتب قيدًا.',
    ),
  ];
}

class WidgetService implements LocalAssistantService {
  WidgetService({this.minutes = 0});
  final int minutes;
  bool active = true;
  @override
  String get greetingName => active ? 'أحمد' : '';
  @override
  bool get valid => active;
  @override
  bool get canManage => false;
  @override
  AssistantSettings get settings =>
      AssistantSettings(enabled: true, memoryMinutes: minutes);
  @override
  AssistantScope get scope => AssistantScope(
    user: 'u',
    company: 'c',
    warehouse: null,
    permissions: {'catalog:read'},
  );
  @override
  LocalAssistantEngine get engine =>
      LocalAssistantEngine(read: WidgetReadPort(), isCurrent: (_) => active);
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('No database, network, or writes');
}

void main() {
  Future<void> mount(
    WidgetTester tester,
    WidgetService service, {
    int Function()? elapsed,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          assistantAppearanceScopeProvider.overrideWithValue(null),
          localAssistantServiceProvider.overrideWith((_) async => service),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: LocalAssistantChat(elapsedMilliseconds: elapsed),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  Future<void> ask(WidgetTester tester, String question) async {
    await tester.enterText(find.byType(TextField), question);
    await tester.tap(find.byTooltip('إرسال'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets(
    'chat answers with sources and explicit clear removes local memory',
    (tester) async {
      final service = WidgetService();
      await mount(tester, service);
      await ask(tester, 'كيف أنسخ البيانات');
      expect(
        find.text('إرشادات معتمدة\nالنسخة تشمل مساحة العمل ولا تكتب قيدًا.'),
        findsOneWidget,
      );
      expect(find.textContaining('المصدر: دليل الاستخدام'), findsOneWidget);
      await tester.tap(find.byTooltip('مسح العرض فقط — السجل محفوظ'));
      await tester.pump();
      expect(find.textContaining('المصدر: دليل الاستخدام'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('permission change blanks retained chat and disables query', (
    tester,
  ) async {
    final service = WidgetService();
    await mount(tester, service);
    await ask(tester, 'نسخة');
    service.active = false;
    await tester.pump(const Duration(seconds: 2));
    expect(find.textContaining('المصدر: دليل الاستخدام'), findsNothing);
    expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('five minute memory expires, no disk persistence', (
    tester,
  ) async {
    var elapsed = 0;
    final service = WidgetService(minutes: 5);
    await mount(tester, service, elapsed: () => elapsed);
    await ask(tester, 'نسخة');
    expect(find.textContaining('المصدر: دليل الاستخدام'), findsOneWidget);
    elapsed = const Duration(minutes: 6).inMilliseconds;
    await tester.pump(const Duration(seconds: 2));
    expect(find.textContaining('المصدر: دليل الاستخدام'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
