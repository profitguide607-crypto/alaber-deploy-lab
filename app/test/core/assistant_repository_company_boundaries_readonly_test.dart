import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/modules/assistant/infrastructure/local_assistant_service.dart';
import 'package:app/modules/assistant/domain/assistant_settings.dart';
import 'package:flutter_test/flutter_test.dart';

import 'guest_authority_test_support.dart';

const _other = 'assistant-test-other-company';
const _question = 'zirconrepositoryprobe';
const _owner = SessionUser(
  id: 'repository-scope-owner',
  email: '',
  isLocalOnly: true,
  isLocalAdmin: true,
);
const _restricted = SessionUser(
  id: 'repository-scope-member',
  email: '',
  isLocalOnly: true,
  companyRoles: {
    guestCompany: CompanyRoleScope(
      roles: ['customer'],
      permissions: ['screen:assistant'],
    ),
  },
);

Future<void> _init(GuestProbeFixture f) async {
  await f.initialize();
  for (final user in [_owner, _restricted]) {
    f.store.put(type: 'session_user', id: user.id, payload: user.toJson());
  }
  for (final company in [guestCompany, _other]) {
    f.store.put(
      type: 'company',
      id: company,
      payload: {'id': company, 'is_active': true, 'local_only': true},
    );
    f.store.put(
      type: 'assistant_config',
      id: 'local-v1',
      scope: company,
      payload: {'enabled': true},
    );
  }
  f.db.setSyncMetadata('local_session_user_id', '');
  _actor(f, _owner);
}

void _actor(GuestProbeFixture f, SessionUser user) {
  (f.container.read(sessionProvider.notifier) as GuestProbeSession).replace(
    user,
  );
}

Future<LocalAssistantService?> _select(
  GuestProbeFixture f,
  String company,
) async {
  f.container.read(selectedCompanyProvider.notifier).select(company);
  return f.container.read(localAssistantServiceProvider.future);
}

Future<String> _approved(
  GuestProbeFixture f,
  String company,
  String answer,
) async {
  // Seed only the in-memory read fixture. The positive mutation path has a
  // separate debug assertion finding; do not mask it in production code.
  final id = 'fixture-faq-$company';
  f.store.put(
    type: 'assistant_faq',
    id: id,
    scope: company,
    payload: {
      'id': id,
      'company_id': company,
      'question': _question,
      'answer': answer,
      'approved': true,
      'published': false,
    },
  );
  return id;
}

void main() {
  test(
    'draft save succeeds and retry with the same ID keeps one row',
    () async {
      final f = GuestProbeFixture();
      addTearDown(f.close);
      await _init(f);
      var service = (await _select(f, guestCompany))!;
      await service.saveDraft(_question, 'retry marker', draftId: 'request-1');
      service = (await _select(f, guestCompany))!;
      await service.saveDraft(_question, 'retry marker', draftId: 'request-1');
      final row = f.store.listScoped('assistant_faq', guestCompany).single;
      expect(row['question'], _question);
      expect(row['approved'], false);
      expect(row['revision'], 1);
      expect(f.db.pendingSyncCount(), 0);
      expect(f.adapter.seen, isEmpty);
    },
  );

  test('review persists without an exception', () async {
    final f = GuestProbeFixture();
    addTearDown(f.close);
    await _init(f);
    final id = await _approved(f, guestCompany, 'review marker');
    final service = (await _select(f, guestCompany))!;
    await service.review(id, approve: false);
    expect(
      f.store.getScoped('assistant_faq', guestCompany, id)?['approved'],
      false,
    );
  });

  test(
    'settings save normally; live permission revocation prevents writes',
    () async {
      final f = GuestProbeFixture();
      addTearDown(f.close);
      await _init(f);
      var service = (await _select(f, guestCompany))!;
      await service.configure(
        AssistantSettings.fromJson({'enabled': true, 'memory_minutes': 15}),
      );
      service = (await _select(f, guestCompany))!;
      f.store.put(
        type: 'session_user',
        id: _owner.id,
        payload: {..._restricted.toJson(), 'id': _owner.id},
      );
      await expectLater(
        service.saveDraft(_question, 'must not persist'),
        throwsA(isA<StateError>()),
      );
      await expectLater(
        service.configure(
          AssistantSettings.fromJson({'enabled': true, 'memory_minutes': 30}),
        ),
        throwsA(isA<StateError>()),
      );
      expect(f.store.listScoped('assistant_faq', guestCompany), isEmpty);
      expect(
        f.store.getScoped(
          'assistant_config',
          guestCompany,
          'local-v1',
        )?['memory_minutes'],
        15,
      );
    },
  );

  test('real FAQ repository returns only selected company answer for identical queries', () async {
    final f = GuestProbeFixture();
    addTearDown(f.close);
    await _init(f);
    final first = await _approved(f, guestCompany, 'first-company-marker');
    final second = await _approved(f, _other, 'second-company-marker');
    for (final (company, id, own, foreign) in [
      (guestCompany, first, 'first-company-marker', 'second-company-marker'),
      (_other, second, 'second-company-marker', 'first-company-marker'),
    ]) {
      final s = (await _select(f, company))!;
      final answer = await s.engine.answer(s.scope, _question);
      expect(answer.sources, [id]);
      expect(answer.text, contains(own));
      expect(answer.text, isNot(contains(foreign)));
    }
    expect(f.db.pendingSyncCount(), 0);
    expect(f.adapter.seen, isEmpty);
  });

  test(
    'manager in another selected company cannot review the foreign row',
    () async {
      final f = GuestProbeFixture();
      addTearDown(f.close);
      await _init(f);
      final foreignId = await _approved(
        f,
        guestCompany,
        'first-company-marker',
      );
      final before = f.store.listScoped('assistant_faq', guestCompany);
      final other = (await _select(f, _other))!;
      expect(other.canManage, true);
      await expectLater(
        other.review(foreignId, approve: false),
        throwsA(
          isA<StateError>().having(
            (x) => x.message,
            'message',
            'assistant_faq_scope',
          ),
        ),
      );
      expect(f.store.listScoped('assistant_faq', guestCompany), before);
      expect(f.store.listScoped('assistant_faq', _other), isEmpty);
    },
  );

  test(
    'company and account switches invalidate prior readers and archive handles',
    () async {
      final f = GuestProbeFixture();
      addTearDown(f.close);
      await _init(f);
      await _approved(f, guestCompany, 'first-company-marker');
      await _approved(f, _other, 'second-company-marker');
      final first = (await _select(f, guestCompany))!;
      await _select(f, _other);
      final staleAnswer = await first.engine.answer(first.scope, _question);
      expect(staleAnswer.refused, true);
      expect(staleAnswer.sources, isEmpty);
      await expectLater(
        first.archiveExchange(_question, 'late answer'),
        throwsA(isA<StateError>()),
      );
      _actor(f, _restricted);
      expect(await _select(f, _other), isNull);
      final member = (await _select(f, guestCompany))!;
      final memberAnswer = await member.engine.answer(member.scope, _question);
      expect(memberAnswer.text, contains('first-company-marker'));
      expect(memberAnswer.text, isNot(contains('second-company-marker')));
      expect(f.store.list('assistant_chat_archive'), isEmpty);
      expect(f.db.pendingSyncCount(), 0);
      expect(f.adapter.seen, isEmpty);
    },
  );
}
