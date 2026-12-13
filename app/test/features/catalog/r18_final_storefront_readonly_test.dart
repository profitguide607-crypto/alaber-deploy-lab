import 'dart:async';

import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/core/sync/sync_providers.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/features/catalog/storefront_refresh.dart';
import 'package:app/features/connect/connect_chat_sheet.dart';
import 'package:app/features/connect/connect_header_button.dart';
import 'package:app/features/connect/connect_models.dart';
import 'package:app/features/connect/connect_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// Provider sentinels and inert status maps only. No database, sync, chat or API.
class _Runtime implements SyncRuntime {
  @override
  dynamic noSuchMethod(Invocation call) => throw StateError('no_runtime_calls');
}

class _Selection extends SelectedCompanyController {
  @override
  String? build() => 'A';
  void change() => state = 'B';
}

class _Session extends SessionController {
  @override
  Future<SessionUser?> build() async =>
      const SessionUser(id: 'viewer', email: '');
  void change() => state = const AsyncData(null);
}

ConnectStatus status({String company = 'A'}) => ConnectStatus.fromJson({
  'merchantId': company,
  'assistantEnabled': true,
  'assistantName': 'Configured assistant',
});
void main() {
  for (final arabic in [true, false]) {
    for (final state in StoreRefreshState.values) {
      test('pull label $state Arabic=$arabic is explicit', () {
        final label = storefrontRefreshLabel(state, arabic);
        expect(label, isNotEmpty);
        if (state == StoreRefreshState.blocked) {
          expect(
            label,
            contains(arabic ? 'لم تُنفّذ المزامنة' : 'sync did not run'),
          );
        }
        if (state == StoreRefreshState.conflict) {
          expect(label, contains(arabic ? 'تعارضات' : 'conflicts'));
        }
        if (state == StoreRefreshState.offline) {
          expect(label, contains(arabic ? 'دون اتصال' : 'offline'));
        }
      });
    }
  }
  Future<ProviderContainer> mount(
    WidgetTester tester,
    Future<ConnectStatus> Function() loader, {
    bool shell = true,
  }) async {
    final c = ProviderContainer(
      overrides: [
        selectedCompanyProvider.overrideWith(_Selection.new),
        sessionProvider.overrideWith(_Session.new),
        syncRuntimeProvider.overrideWith((_) => _Runtime()),
        connectStatusProvider.overrideWith((_, _) => loader()),
      ],
    );
    addTearDown(c.dispose);
    await c.read(sessionProvider.future);
    if (shell) c.read(syncRuntimeProvider);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: const MaterialApp(home: Scaffold(body: ConnectHeaderButton())),
      ),
    );
    await tester.pump();
    return c;
  }

  testWidgets('standalone icon does not initialize status transport', (
    t,
  ) async {
    var calls = 0;
    await mount(t, () {
      calls++;
      return Future.value(status());
    }, shell: false);
    expect(calls, 0);
    await t.tap(find.byKey(const Key('connect-assistant-glyph')));
    await t.pump();
    expect(find.byType(ConnectChatSheet), findsNothing);
    expect(find.textContaining('المساعد غير مفعّل'), findsOneWidget);
  });
  testWidgets(
    'shell-owned first status initializes and async readiness updates icon callback',
    (t) async {
      final pending = Completer<ConnectStatus>();
      var calls = 0;
      await mount(t, () {
        calls++;
        return pending.future;
      });
      expect(calls, 1);
      pending.complete(status());
      await t.pump();
      await t.pump();
      await t.tap(find.byKey(const Key('connect-assistant-glyph')));
      await t.pumpAndSettle();
      expect(find.byType(ConnectChatSheet), findsOneWidget);
      expect(find.text('Configured assistant'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    },
  );
  testWidgets('foreign-company status never opens configured assistant', (
    t,
  ) async {
    await mount(t, () => Future.value(status(company: 'B')));
    await t.pump();
    await t.tap(find.byKey(const Key('connect-assistant-glyph')));
    await t.pump();
    expect(find.byType(ConnectChatSheet), findsNothing);
    expect(find.textContaining('المساعد غير مفعّل'), findsOneWidget);
  });
  testWidgets('retained callback cannot open assistant after company switch', (
    t,
  ) async {
    final c = await mount(t, () => Future.value(status()));
    await t.pump();
    final callback = t.widget<IconButton>(find.byType(IconButton)).onPressed!;
    (c.read(selectedCompanyProvider.notifier) as _Selection).change();
    callback();
    await t.pump();
    expect(find.byType(ConnectChatSheet), findsNothing);
    expect(t.takeException(), isNull);
  });
  testWidgets('retained callback cannot open assistant after logout', (
    t,
  ) async {
    final c = await mount(t, () => Future.value(status()));
    await t.pump();
    final callback = t.widget<IconButton>(find.byType(IconButton)).onPressed!;
    (c.read(sessionProvider.notifier) as _Session).change();
    callback();
    await t.pump();
    expect(find.byType(ConnectChatSheet), findsNothing);
    expect(t.takeException(), isNull);
  });
}
