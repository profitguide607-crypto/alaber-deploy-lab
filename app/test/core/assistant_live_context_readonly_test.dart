import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/modules/assistant/infrastructure/local_assistant_service.dart';
import 'package:app/modules/assistant/presentation/local_assistant_chat.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'guest_authority_test_support.dart';

const _member = SessionUser(
  id: 'scope-probe-member',
  email: '',
  isLocalOnly: true,
  companyRoles: {
    guestCompany: CompanyRoleScope(
      roles: ['customer'],
      permissions: ['screen:assistant', 'catalog:read'],
    ),
  },
);

Future<LocalAssistantService> _setup(GuestProbeFixture f) async {
  await f.initialize();
  (f.container.read(sessionProvider.notifier) as GuestProbeSession).replace(
    _member,
  );
  f.store.put(type: 'session_user', id: _member.id, payload: _member.toJson());
  f.store.put(
    type: 'company',
    id: guestCompany,
    payload: {'id': guestCompany, 'is_active': true, 'local_only': true},
  );
  f.store.put(
    type: 'assistant_config',
    id: 'local-v1',
    scope: guestCompany,
    payload: {'enabled': true, 'memory_minutes': 5},
  );
  f.db.setSyncMetadata('local_session_user_id', '');
  f.container.read(selectedCompanyProvider.notifier).select(guestCompany);
  final service = await f.container.read(localAssistantServiceProvider.future);
  return service!;
}

void main() {
  test('non-manager cannot persist FAQ or approve a foreign draft', () async {
    final f = GuestProbeFixture();
    addTearDown(f.close);
    final service = await _setup(f);
    expect(service.valid, true);
    expect(service.canManage, false);
    await expectLater(
      service.saveDraft('Probe query', 'Probe answer'),
      throwsA(isA<StateError>()),
    );
    await expectLater(
      service.review('foreign-draft', approve: true),
      throwsA(isA<StateError>()),
    );
    expect(f.store.list('assistant_faq'), isEmpty);
    expect(f.db.pendingSyncCount(), 0);
    expect(f.adapter.seen, isEmpty);
  });

  for (final source in [
    'personal:sentinel',
    'payment:sentinel',
    'delivery:sentinel',
    'product:sentinel',
  ]) {
    test('private source $source cannot become a shared FAQ', () async {
      final f = GuestProbeFixture();
      addTearDown(f.close);
      final service = await _setup(f);
      await expectLater(
        service.saveDraft('Probe query', 'Private sentinel', sources: [source]),
        throwsA(isA<StateError>()),
      );
      expect(f.store.list('assistant_faq'), isEmpty);
      expect(f.adapter.seen, isEmpty);
    });
  }

  testWidgets(
    'persisted permission revocation clears an already open chat and blocks archive',
    (tester) async {
      final f = GuestProbeFixture();
      addTearDown(f.close);
      late LocalAssistantService service;
      await tester.runAsync(() async {
        service = await _setup(f);
      });
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: f.container,
          child: const MaterialApp(home: Scaffold(body: LocalAssistantChat())),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'كيف أنسخ البيانات');
      await tester.runAsync(() async {
        await tester.tap(find.byTooltip('إرسال'));
        for (
          var i = 0;
          i < 100 && f.store.list('assistant_chat_archive').isEmpty;
          i++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      });
      await tester.pumpAndSettle();
      expect(find.text('نسخ'), findsOneWidget);
      final before = f.store.list('assistant_chat_archive');
      expect(before, hasLength(1));
      final live = Map<String, dynamic>.from(_member.toJson());
      live['companyRoles'] = [
        {
          'companyId': guestCompany,
          'roles': ['customer'],
          'permissions': ['catalog:read'],
        },
      ];
      // Isolated metadata fixture mutation: NOT a compiled UI admin operation.
      f.store.put(type: 'session_user', id: _member.id, payload: live);
      expect(service.valid, false);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('نسخ'), findsNothing);
      await tester.runAsync(() async {
        await expectLater(
          service.archiveExchange('late query', 'late answer'),
          throwsA(isA<StateError>()),
        );
      });
      expect(f.store.list('assistant_chat_archive'), before);
      expect(f.db.pendingSyncCount(), 0);
      expect(f.adapter.seen, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
