import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/modules/assistant/infrastructure/assistant_appearance_store.dart';
import 'package:app/modules/assistant/infrastructure/local_assistant_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'guest_authority_test_support.dart';

void main() {
  test('temporary owner can open assistant and move dock without remembering login', () async {
    final f = GuestProbeFixture();
    addTearDown(f.close);
    await f.initialize();
    const owner = SessionUser(
      id: 'local-owner-test',
      email: '',
      isLocalOnly: true,
      isLocalAdmin: true,
    );
    final controller =
        f.container.read(sessionProvider.notifier) as GuestProbeSession;
    controller.replace(owner);
    f.store.put(type: 'session_user', id: owner.id, payload: owner.toJson());
    f.store.put(
      type: 'company',
      id: guestCompany,
      payload: {'id': guestCompany, 'is_active': true, 'local_only': true},
    );
    f.container.read(selectedCompanyProvider.notifier).select(guestCompany);
    f.db.setSyncMetadata('local_session_user_id', '');
    final service = await f.container.read(
      localAssistantServiceProvider.future,
    );
    expect(service?.valid, isTrue);
    final scope = f.container.read(assistantAppearanceScopeProvider);
    final appearance = f.container.read(assistantAppearanceProvider.notifier);
    expect(
      appearance.saveFor(
        scope,
        f.container.read(assistantAppearanceProvider).copyWith(y: .2),
      ),
      isTrue,
    );
    expect(f.db.syncMetadata('local_session_user_id'), '');
    expect(f.container.read(assistantAppearanceProvider).y, .2);
    f.db.setSyncMetadata('local_session_user_id', 'different-owner');
    expect(service!.valid, isFalse);
    expect(
      appearance.saveFor(
        scope,
        f.container.read(assistantAppearanceProvider).copyWith(y: .7),
      ),
      isFalse,
    );
    f.db.setSyncMetadata('local_session_user_id', '');
    controller.replace(null);
    expect(service.valid, isFalse);
    expect(f.db.pendingSyncCount(), 0);
    expect(f.adapter.seen, isEmpty);
  });
}
