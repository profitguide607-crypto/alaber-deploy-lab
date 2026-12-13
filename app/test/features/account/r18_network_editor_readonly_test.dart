import 'dart:async';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/core/widgets/save_feedback.dart';
import 'package:app/features/account/network_settings_screen.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Settings extends NetworkSettingsController {
  final completion = Completer<void>();
  bool fail = false;
  bool loadFailure = false;
  int calls = 0;
  @override
  NetworkSettings build() => const NetworkSettings.defaults();
  @override
  Future<void> waitUntilLoaded() async {
    if (loadFailure) throw StateError('unavailable');
  }

  @override
  Future<void> update(
    NetworkSettings next, {
    bool Function()? isCurrent,
  }) async {
    calls++;
    await completion.future;
    if (fail || !(isCurrent?.call() ?? true)) {
      throw StateError('sensitive-endpoint-details');
    }
    state = next;
  }

  void externalChange() => state = state.copyWith(programId: 'external');
}

class _Session extends SessionController {
  @override
  Future<SessionUser?> build() async =>
      const SessionUser(id: 'ui', email: 'ui@example.invalid');
  void expireTest() => state = const AsyncData(null);
}

void main() {
  late ProviderContainer container;
  late _Settings settings;
  Future<void> mount(
    WidgetTester tester, {
    double width = 1000,
    bool loadFailure = false,
  }) async {
    tester.view.physicalSize = Size(width, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    settings = _Settings()..loadFailure = loadFailure;
    final unavailable = Completer<LocalDatabase>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          networkSettingsProvider.overrideWith(() => settings),
          sessionProvider.overrideWith(_Session.new),
          localDatabaseProvider.overrideWith((_) => unavailable.future),
        ],
        child: Builder(
          builder: (context) {
            container = ProviderScope.containerOf(context);
            return const MaterialApp(home: NetworkSettingsScreen());
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder input(String label) => find.byWidgetPredicate(
    (w) => w is TextField && w.decoration?.labelText == label,
  );
  Future<void> edit(WidgetTester tester, String value) async {
    final field = input('Program ID');
    await tester.scrollUntilVisible(
      field,
      350,
      scrollable: find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .first,
    );
    await tester.enterText(field, value);
    await tester.pump();
  }

  Finder save() => find.byType(SaveFeedbackButton);

  testWidgets(
    'draft edits do not apply settings or call persistence before explicit save',
    (tester) async {
      await mount(tester);
      await edit(tester, 'draft-only');
      expect(settings.calls, 0);
      expect(container.read(networkSettingsProvider).programId, 'alaber');
      final button = tester.widget<FilledButton>(
        find.descendant(of: save(), matching: find.byType(FilledButton)),
      );
      expect(button.style!.backgroundColor!.resolve({}), Colors.red.shade700);
      expect(container.read(networkSettingsProvider).allowsNetwork, isFalse);
      expect(container.read(networkSettingsProvider).syncEnabled, isFalse);
    },
  );
  testWidgets('pending save is single-submit and cannot claim success', (
    tester,
  ) async {
    await mount(tester);
    await edit(tester, 'draft-only');
    await tester.tap(save());
    await tester.tap(save());
    await tester.pump();
    expect(settings.calls, 1);
    expect(find.text('Saving…'), findsOneWidget);
    expect(container.read(networkSettingsProvider).programId, 'alaber');
    expect(find.text('Saved'), findsNothing);
    settings.completion.complete();
    await tester.pumpAndSettle();
  });
  testWidgets(
    'confirmed local save stays on screen green then white without re-saving',
    (tester) async {
      await mount(tester);
      await edit(tester, 'reviewed');
      await tester.tap(save());
      await tester.pump();
      settings.completion.complete();
      await tester.pump();
      await tester.pump();
      expect(find.byType(NetworkSettingsScreen), findsOneWidget);
      expect(find.text('Saved'), findsOneWidget);
      expect(container.read(networkSettingsProvider).programId, 'reviewed');
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Saved'), findsNothing);
      expect(settings.calls, 1);
      expect(container.read(networkSettingsProvider).allowsNetwork, isFalse);
    },
  );
  testWidgets(
    'failure keeps input and never exposes raw endpoint error or applied state',
    (tester) async {
      await mount(tester);
      settings.fail = true;
      await edit(tester, 'retained');
      await tester.tap(save());
      await tester.pump();
      settings.completion.complete();
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(input('Program ID')).controller!.text,
        'retained',
      );
      expect(find.textContaining('sensitive-endpoint-details'), findsNothing);
      expect(find.text('Saved'), findsNothing);
      expect(container.read(networkSettingsProvider).programId, 'alaber');
      expect(find.textContaining('تعذر اعتماد الإعدادات'), findsOneWidget);
    },
  );
  testWidgets('late response after session change cannot publish success', (
    tester,
  ) async {
    await mount(tester);
    await edit(tester, 'old-user');
    await tester.tap(save());
    await tester.pump();
    (container.read(sessionProvider.notifier) as _Session).expireTest();
    settings.completion.complete();
    await tester.pumpAndSettle();
    expect(find.text('Saved'), findsNothing);
    expect(container.read(networkSettingsProvider).programId, 'alaber');
    expect(settings.calls, 1);
  });
  testWidgets('external settings change is not overwritten by stale draft', (
    tester,
  ) async {
    await mount(tester);
    await edit(tester, 'stale');
    settings.externalChange();
    await tester.pump();
    await tester.tap(save());
    await tester.pump();
    expect(settings.calls, 0);
    expect(container.read(networkSettingsProvider).programId, 'external');
    expect(find.textContaining('تغيرت الإعدادات من مسار آخر'), findsOneWidget);
  });
  testWidgets('load failure cannot present editable fabricated settings', (
    tester,
  ) async {
    await mount(tester, loadFailure: true);
    expect(find.textContaining('تعذر تحميل إعدادات الجهاز'), findsOneWidget);
    expect(find.byType(SaveFeedbackButton), findsNothing);
    expect(settings.calls, 0);
  });
  testWidgets(
    'retry reloads settings without enabling network or persistence',
    (tester) async {
      await mount(tester, loadFailure: true);
      settings.loadFailure = false;
      await tester.tap(find.textContaining('تعذر تحميل إعدادات الجهاز'));
      await tester.pumpAndSettle();
      expect(find.byType(SaveFeedbackButton), findsOneWidget);
      expect(settings.calls, 0);
      expect(container.read(networkSettingsProvider).allowsNetwork, isFalse);
      expect(container.read(networkSettingsProvider).syncEnabled, isFalse);
    },
  );
  testWidgets(
    'narrow settings layout preserves draft fields without overflow',
    (tester) async {
      await mount(tester, width: 375);
      expect(tester.takeException(), isNull);
      await edit(tester, 'narrow');
      expect(tester.takeException(), isNull);
      expect(settings.calls, 0);
    },
  );
}
