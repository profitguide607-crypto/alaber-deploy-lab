import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/modules/messaging/infrastructure/messaging_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import 'guest_authority_test_support.dart';

void main() {
  for (final flag in [true, 1]) {
    for (final remembered in ['', 'chat-owner', 'different-owner']) {
      test(
        'LOCAL chat company=$flag remembered=$remembered respects live authority',
        () async {
          final f = GuestProbeFixture();
          addTearDown(f.close);
          await f.initialize();
          const actor = SessionUser(
            id: 'chat-owner',
            email: '',
            isLocalOnly: true,
            isLocalAdmin: true,
          );
          final controller =
              f.container.read(sessionProvider.notifier) as GuestProbeSession;
          controller.replace(actor);
          f.store.put(
            type: 'session_user',
            id: actor.id,
            payload: actor.toJson(),
          );
          f.store.put(
            type: 'company',
            id: guestCompany,
            payload: {
              'id': guestCompany,
              'is_active': true,
              'local_only': flag,
            },
          );
          f.container
              .read(selectedCompanyProvider.notifier)
              .select(guestCompany);
          f.db.setSyncMetadata('local_session_user_id', remembered);
          final repo = await f.container.read(messagingProvider.future);
          if (remembered == 'different-owner') {
            expect(repo, isNull);
          } else {
            expect(repo, isNotNull);
            expect(repo!.local, isTrue);
            expect(repo.valid, isTrue);
            expect(await repo.rooms(), isEmpty);
            expect(f.db.syncMetadata('local_session_user_id'), remembered);
            f.db.setSyncMetadata('local_session_user_id', 'different-owner');
            expect(repo.valid, isFalse);
            await expectLater(repo.rooms(), throwsStateError);
            f.db.setSyncMetadata('local_session_user_id', remembered);
            expect(repo.valid, isTrue);
            controller.replace(null);
            expect(repo.valid, isFalse);
            controller.replace(actor);
            expect(repo.valid, isTrue);
            f.db.setSyncMetadata('restore_review_required', 'yes');
            expect(repo.valid, isFalse);
            await expectLater(repo.rooms(), throwsStateError);
            expect(f.db.syncMetadata('restore_review_required'), 'yes');
          }
          expect(f.adapter.seen, isEmpty);
          expect(f.db.pendingSyncCount(), 0);
        },
      );
    }
  }
  for (final flag in [false, 0, 'true', '1', null]) {
    test('LOCAL chat rejects non-local company flag $flag', () async {
      final f = GuestProbeFixture();
      addTearDown(f.close);
      await f.initialize();
      const actor = SessionUser(
        id: 'chat-owner',
        email: '',
        isLocalOnly: true,
        isLocalAdmin: true,
      );
      (f.container.read(sessionProvider.notifier) as GuestProbeSession).replace(
        actor,
      );
      f.store.put(type: 'session_user', id: actor.id, payload: actor.toJson());
      f.store.put(
        type: 'company',
        id: guestCompany,
        payload: {'id': guestCompany, 'local_only': flag},
      );
      f.container.read(selectedCompanyProvider.notifier).select(guestCompany);
      f.db.setSyncMetadata('local_session_user_id', actor.id);
      expect(await f.container.read(messagingProvider.future), isNull);
      expect(f.adapter.seen, isEmpty);
    });
  }
}
