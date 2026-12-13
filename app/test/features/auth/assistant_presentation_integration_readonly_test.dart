import 'dart:io';
import 'dart:ui' as ui;

import 'package:app/core/database/local_database.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/features/connect/connect_assistant.dart';
import 'package:app/modules/assistant/domain/assistant_contracts.dart';
import 'package:app/modules/assistant/domain/assistant_intent.dart';
import 'package:app/modules/assistant/domain/assistant_settings.dart';
import 'package:app/modules/assistant/infrastructure/assistant_appearance_store.dart';
import 'package:app/modules/assistant/infrastructure/local_assistant_service.dart';
import 'package:app/modules/assistant/presentation/assistant_avatar.dart';
import 'package:app/modules/assistant/presentation/local_assistant_chat.dart';
import 'package:app/modules/assistant/presentation/local_assistant_entry.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../core/guest_authority_test_support.dart';
import '../../core/printing/r30_assistant_chat_widget_readonly_test.dart'
    as fixture;

class PresentationService extends fixture.WidgetService {
  bool floating = true;
  @override
  AssistantSettings get settings =>
      AssistantSettings(enabled: true, floating: floating);
  @override
  AssistantScope get scope => AssistantScope(
    user: 'u',
    company: 'c',
    warehouse: null,
    permissions: {'catalog:read', 'screen:assistant'},
  );
  @override
  Future<void> archiveExchange(String question, String answer) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late LocalDatabase db;
  late ProviderContainer container;
  late PresentationService service;
  setUpAll(() async {
    for (final font in [
      'MaterialIcons',
      'Cairo',
      'NotoSansArabic',
      'NotoSans',
    ]) {
      final path = switch (font) {
        'MaterialIcons' => 'fonts/MaterialIcons-Regular.otf',
        'Cairo' => 'assets/fonts/Cairo-Variable.ttf',
        _ => 'assets/fonts/$font-Regular.ttf',
      };
      await (FontLoader(font)..addFont(rootBundle.load(path))).load();
    }
  });
  setUp(() async {
    db = LocalDatabase.inMemoryForTest(sqlite3.open(':memory:', uri: true));
    service = PresentationService();
    container = ProviderContainer(
      overrides: [
        localDatabaseProvider.overrideWith((_) async => db),
        sessionProvider.overrideWith(
          () => GuestProbeSession(
            const SessionUser(id: 'u', email: '', isLocalOnly: false),
          ),
        ),
        networkSettingsProvider.overrideWith(GuestProbeSettings.new),
        localAssistantServiceProvider.overrideWith((_) async => service),
      ],
    );
    await container.read(localDatabaseProvider.future);
    await container.read(sessionProvider.future);
    container.read(selectedCompanyProvider.notifier).select('c');
  });
  tearDown(() {
    container.dispose();
    db.close();
  });

  Future<void> mount(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: AppTheme.light,
          home: Scaffold(
            body: RepaintBoundary(
              key: const Key('assistant-ui-evidence'),
              child: child,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'merchant is selected from four real options and persisted without granting reports permission',
    (tester) async {
      await mount(tester, const LocalAssistantChat(screenPath: '/catalog'));
      final dropdown = find.byType(DropdownButtonFormField<AssistantPersona>);
      expect(
        tester
            .widget<DropdownButton<AssistantPersona>>(
              find.descendant(
                of: dropdown,
                matching: find.byType(DropdownButton<AssistantPersona>),
              ),
            )
            .items!
            .length,
        4,
      );
      await tester.tap(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('مساعد التاجر').last);
      await tester.pumpAndSettle();
      expect(
        container.read(assistantAppearanceProvider).persona,
        AssistantPersona.merchant,
      );
      expect(service.scope.permissions, isNot(contains('reports:read')));
      await tester.enterText(find.byType(TextField), 'كيف أقرأ التقرير');
      await tester.tap(find.byTooltip('إرسال'));
      await tester.pumpAndSettle();
      expect(
        find.text('لا تتوفر صلاحية أو سياق صالح لهذه الإجابة.'),
        findsOneWidget,
      );
      expect(find.text('إرشادات معتمدة'), findsNothing);
      expect(
        tester
            .widget<AssistantAvatar>(find.byType(AssistantAvatar).first)
            .expression,
        AssistantExpression.alert,
      );
      expect(db.pendingSyncCount(), 0);
      expect(db.entityRecords('order'), isEmpty);
      expect(db.entityRecords('cart_line'), isEmpty);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'header persona resets for another account without sharing previous local choice',
    (tester) async {
      final oldScope = container.read(assistantAppearanceScopeProvider)!;
      container
          .read(assistantAppearanceProvider.notifier)
          .saveFor(
            oldScope,
            container
                .read(assistantAppearanceProvider)
                .copyWith(persona: AssistantPersona.merchant),
          );
      await mount(tester, const LocalAssistantHeaderEntry());
      expect(
        tester.widget<AssistantAvatar>(find.byType(AssistantAvatar)).persona,
        AssistantPersona.merchant,
      );
      (container.read(sessionProvider.notifier) as GuestProbeSession).replace(
        const SessionUser(id: 'other-u', email: '', isLocalOnly: false),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<AssistantAvatar>(find.byType(AssistantAvatar)).persona,
        AssistantPersona.customerService,
      );
      expect(
        container
            .read(assistantAppearanceProvider.notifier)
            .saveFor(oldScope, container.read(assistantAppearanceProvider)),
        false,
      );
    },
  );

  testWidgets(
    'local overlay uses one shared floating entry and preserves floating-disabled gate',
    (tester) async {
      await mount(
        tester,
        const LocalAssistantOverlay(
          showFloating: true,
          child: Text('Existing app'),
        ),
      );
      expect(find.byType(FloatingActionButton), findsOneWidget);
      service.floating = false;
      container.invalidate(localAssistantServiceProvider);
      await tester.pumpAndSettle();
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.text('Existing app'), findsOneWidget);
    },
  );

  testWidgets(
    'local assistant dock is visible on catalog and cart through the app overlay',
    (tester) async {
      await mount(
        tester,
        const ConnectAssistantOverlay(
          screenName: 'HomeScreen',
          child: Text('Catalog'),
        ),
      );
      expect(find.byType(FloatingActionButton), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await mount(
        tester,
        const ConnectAssistantOverlay(
          screenName: 'CartScreen',
          child: Text('Cart'),
        ),
      );
      expect(find.byType(FloatingActionButton), findsOneWidget);
    },
  );

  testWidgets(
    'source read changes expression without claiming business operation success',
    (tester) async {
      await mount(tester, const LocalAssistantChat());
      await tester.enterText(find.byType(TextField), 'كيف أحمي بياناتي');
      await tester.tap(find.byTooltip('إرسال'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<AssistantAvatar>(find.byType(AssistantAvatar).first)
            .expression,
        AssistantExpression.success,
      );
      expect(find.textContaining('المصدر: دليل الاستخدام'), findsOneWidget);
      expect(db.pendingSyncCount(), 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'actual four-persona bundled widget evidence at 390px has no overflow',
    (tester) async {
      await mount(
        tester,
        SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'مساعد ALABER',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                ),
                const Text('شخصيات محلية — لا تغيّر الصلاحيات'),
                const SizedBox(height: 16),
                for (final persona in AssistantPersona.values)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(assistantPersonaLabel(persona)),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 15,
                            runSpacing: 12,
                            children: [
                              for (final expression
                                  in AssistantExpression.values)
                                AssistantAvatar(
                                  persona: persona,
                                  expression: expression,
                                  size: 42,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                const Text(
                  'الحالات: جاهز • إجابة نصية • قراءة • تنبيه • اكتمال القراءة',
                ),
                const Text(
                  'هذه معاينة Widgets وليست شهادة جهاز أو نشر إنتاجي.',
                ),
              ],
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      final output = Platform.environment['ALABER_ASSISTANT_UI_EVIDENCE'];
      if (output != null) {
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const Key('assistant-ui-evidence')),
        );
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 1.5);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          Directory(output).createSync(recursive: true);
          File('$output/assistant-personas-ar-widget.png')
              .writeAsBytesSync(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
    },
  );
}
