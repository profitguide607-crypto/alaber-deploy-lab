import 'dart:async';

import 'package:app/core/session/session_providers.dart';
import 'package:app/core/session/sign_out_action.dart';
import 'package:app/core/widgets/account_sign_out_button.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _Session extends SessionController {
  _Session({this.user});
  final SessionUser? user;
  final pending = Completer<void>();
  int calls = 0;
  bool reject = false;
  @override
  Future<SessionUser?> build() async => user;
  @override
  Future<void> signOut() async {
    calls++;
    if (reject) throw StateError('simulated session teardown failure');
    await pending.future;
    state = const AsyncData(null);
  }
}

const _ordinary = SessionUser(id: 'ui-only', email: 'ui@example.invalid');

void main() {
  test('top and bottom actions serialize one sign-out operation', () async {
    final done = Completer<void>();
    var calls = 0;
    final action = SignOutAction(() {
      calls++;
      return done.future;
    });
    addTearDown(action.dispose);
    final a = action.run();
    final b = action.run();
    expect(identical(a, b), isTrue);
    expect(calls, 1);
    expect(action.busy, isTrue);
    done.complete();
    await Future.wait([a, b]);
    expect(action.busy, isFalse);
  });

  test('reentrant listener cannot start another logout', () async {
    final done = Completer<void>();
    var calls = 0;
    final action = SignOutAction(() {
      calls++;
      return done.future;
    });
    addTearDown(action.dispose);
    Future<void>? concurrent;
    action.addListener(() {
      if (action.busy) concurrent = action.run();
    });
    final first = action.run();
    expect(identical(first, concurrent), isTrue);
    expect(calls, 1);
    done.complete();
    await first;
  });

  test(
    'failed logout clears busy and permits retry without hiding error',
    () async {
      var calls = 0;
      final action = SignOutAction(() async {
        if (++calls == 1) throw StateError('failure');
      });
      addTearDown(action.dispose);
      await expectLater(action.run(), throwsStateError);
      expect(action.busy, isFalse);
      await action.run();
      expect(calls, 2);
    },
  );

  test('disposing during sign-out does not notify a dead widget', () async {
    final done = Completer<void>();
    final action = SignOutAction(() => done.future);
    final operation = action.run();
    action.dispose();
    done.complete();
    await operation;
  });

  Future<void> mount(WidgetTester tester, _Session session) async {
    final router = GoRouter(
      initialLocation: '/account',
      routes: [
        GoRoute(
          path: '/account',
          builder: (_, _) => const Scaffold(
            body: Column(
              children: [
                AccountSignOutButton(compact: true),
                AccountSignOutButton(),
              ],
            ),
          ),
        ),
        GoRoute(
          path: '/catalog',
          builder: (_, _) => const Text('signed out route'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sessionProvider.overrideWith(() => session)],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('both controls work for an ordinary user with no admin rights', (
    tester,
  ) async {
    final session = _Session(user: _ordinary);
    await mount(tester, session);
    expect(find.byIcon(Icons.logout), findsNWidgets(2));
    expect(find.text('Sign out'), findsOneWidget);
    await tester.tap(find.byType(IconButton));
    await tester.pump();
    expect(session.calls, 1);
    expect(
      tester.widget<IconButton>(find.byType(IconButton)).onPressed,
      isNull,
    );
    expect(tester.widget<ListTile>(find.byType(ListTile)).onTap, isNull);
    expect(_ordinary.companyRoles, isEmpty);
    session.pending.complete();
    await tester.pumpAndSettle();
    expect(find.text('signed out route'), findsOneWidget);
  });

  testWidgets('bottom action uses the same session operation', (tester) async {
    final session = _Session(user: _ordinary);
    await mount(tester, session);
    await tester.tap(find.byType(ListTile));
    await tester.pump();
    expect(session.calls, 1);
    session.pending.complete();
    await tester.pumpAndSettle();
    expect(find.text('signed out route'), findsOneWidget);
  });

  testWidgets('no session exposes neither logout action', (tester) async {
    await mount(tester, _Session());
    expect(find.byIcon(Icons.logout), findsNothing);
  });

  testWidgets('failure stays on account screen and re-enables both controls', (
    tester,
  ) async {
    final session = _Session(user: _ordinary)..reject = true;
    await mount(tester, session);
    await tester.tap(find.byType(ListTile));
    await tester.pumpAndSettle();
    expect(find.text('signed out route'), findsNothing);
    expect(
      find.text('Sign out did not complete. Please retry.'),
      findsOneWidget,
    );
    expect(
      tester.widget<IconButton>(find.byType(IconButton)).onPressed,
      isNotNull,
    );
    expect(tester.widget<ListTile>(find.byType(ListTile)).onTap, isNotNull);
    expect(session.calls, 1);
  });
}
