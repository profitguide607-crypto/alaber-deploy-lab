import 'package:app/core/data_witness/witness_context_guard.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'guest_authority_test_support.dart';

const member = SessionUser(
  id: 'existing-data-owner',
  email: '',
  companyRoles: {guestCompany: CompanyRoleScope()},
);
final guardProvider = Provider<void Function() Function()>(
  (ref) =>
      () => captureWitnessContextGuard(ref, guestCompany),
);
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late GuestProbeFixture f;
  void actor(SessionUser? user) =>
      (f.container.read(sessionProvider.notifier) as GuestProbeSession).replace(
        user,
      );
  setUp(() async {
    f = GuestProbeFixture();
    await f.initialize();
    actor(member);
  });
  tearDown(() => f.close());
  test('2 real authority guard accepts active company member without writing anything', () {
    f.container.read(guardProvider)()();
    expect(f.db.pendingSyncCount(), 0);
    expect(f.adapter.seen, isEmpty);
  });
  for (final mode in [
    'guest',
    'inactive',
    'password-change',
    'no-company',
    'wrong-company',
    'restore',
    'signed-out',
  ]) {
    test('2 real authority guard rejects $mode before client operation', () {
      if (mode == 'guest') {
        actor(const SessionUser(id: 'guest', email: '', isGuest: true));
      }
      if (mode == 'inactive') {
        actor(const SessionUser(id: 'owner', email: '', isActive: false));
      }
      if (mode == 'password-change') {
        actor(
          const SessionUser(id: 'owner', email: '', mustChangePassword: true),
        );
      }
      if (mode == 'no-company') {
        actor(const SessionUser(id: 'owner', email: ''));
      }
      if (mode == 'wrong-company') {
        f.container.read(selectedCompanyProvider.notifier).select('foreign');
      }
      if (mode == 'restore') {
        f.db.setSyncMetadata('restore_review_required', 'yes');
      }
      if (mode == 'signed-out') actor(null);
      expect(
        () => f.container.read(guardProvider)(),
        throwsA(isA<LocalWriteBlocked>()),
      );
      expect(f.db.pendingSyncCount(), 0);
      expect(f.adapter.seen, isEmpty);
    });
  }
  for (final mode in ['actor', 'company', 'endpoint', 'restore']) {
    test(
      '2 captured real guard rejects changed $mode after await boundary',
      () {
        final check = f.container.read(guardProvider)();
        if (mode == 'actor') {
          actor(
            const SessionUser(
              id: 'different-owner',
              email: '',
              companyRoles: {guestCompany: CompanyRoleScope()},
            ),
          );
        }
        if (mode == 'company') {
          f.container.read(selectedCompanyProvider.notifier).select('foreign');
        }
        if (mode == 'endpoint') {
          final settings = f.container.read(networkSettingsProvider);
          (f.container.read(
            networkSettingsProvider.notifier,
          ) as GuestProbeSettings).replace(
            settings.copyWith(
              apiBaseUrl: 'https://other.invalid/v1',
              cloudApiBaseUrl: 'https://other.invalid/v1',
            ),
          );
        }
        if (mode == 'restore') {
          f.db.setSyncMetadata('restore_review_required', 'yes');
        }
        expect(check, throwsA(isA<LocalWriteBlocked>()));
        expect(f.db.pendingSyncCount(), 0);
        expect(f.adapter.seen, isEmpty);
      },
    );
  }
}
