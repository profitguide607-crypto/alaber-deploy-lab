import 'package:app/core/session/session_providers.dart';
import 'package:app/features/account/company_admin_repository.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'guest_authority_test_support.dart';

final privateRole = 'native:v1:${'a' * 64}';
SessionUser manager({
  List<String>? permissions,
  bool local = false,
  bool guest = false,
  bool active = true,
  bool password = false,
}) => SessionUser(
  id: 'role-manager',
  email: 'manager@example.invalid',
  isLocalOnly: local,
  isGuest: guest,
  isActive: active,
  mustChangePassword: password,
  companyRoles: {
    guestCompany: CompanyRoleScope(
      permissions: permissions ?? ['companies:manage', 'users:manage'],
    ),
  },
);
void main() {
  late GuestProbeFixture x;
  setUp(() async {
    x = GuestProbeFixture();
    await x.initialize();
    (x.container.read(sessionProvider.notifier) as GuestProbeSession).replace(
      manager(),
    );
    x.adapter.respond = (request) =>
        x.adapter.jsonResponse({'status': 'revoked'});
  });
  tearDown(() => x.close());
  test('existing scoped remove sends only encoded DELETE, never changes local identities or outbox', () async {
    final users = x.db.entityRecords('session_user');
    await x.container
        .read(companyAdminRepositoryProvider)
        .removeRole(guestCompany, 'member-1', privateRole);
    final request = x.adapter.seen.single;
    expect(request.method, 'DELETE');
    expect(
      request.path,
      '/companies/$guestCompany/users/member-1/roles/${Uri.encodeComponent(privateRole)}',
    );
    expect(x.db.entityRecords('session_user'), users);
    expect(x.db.pendingSyncCount(), 0);
  });
  test('imported private roles are never assignable even for a full company manager', () async {
    await expectLater(
      () => x.container
          .read(companyAdminRepositoryProvider)
          .assignRole(guestCompany, 'member-1', privateRole),
      throwsArgumentError,
    );
    expect(x.adapter.seen, isEmpty);
  });
  test('versioned private role removes only through the scoped server endpoint', () async {
    final role = 'native:v2:${'a' * 64}';
    await x.container
        .read(companyAdminRepositoryProvider)
        .removeRole(guestCompany, 'member-1', role);
    expect(x.adapter.seen.single.method, 'DELETE');
    expect(
      x.adapter.seen.single.path,
      '/companies/$guestCompany/users/member-1/roles/${Uri.encodeComponent(role)}',
    );
    expect(x.db.pendingSyncCount(), 0);
  });
  test(
    'versioned private role cannot be assigned through generic administration',
    () async {
      await expectLater(
        () => x.container
            .read(companyAdminRepositoryProvider)
            .assignRole(guestCompany, 'member-1', 'native:v2:${'a' * 64}'),
        throwsArgumentError,
      );
      expect(x.adapter.seen, isEmpty);
    },
  );
  for (final role in [
    'admin',
    'native:v2:${'A' * 64}',
    'native:v2:short',
    'native:v1:short',
    'native:v1:${'A' * 64}',
    'native:v3:${'a' * 64}',
    'native:v1:${'a' * 64}/../admin',
    'native:v1:${'a' * 64}\n',
  ]) {
    test('malformed or reserved role $role cannot leave the client', () async {
      await expectLater(
        () => x.container
            .read(companyAdminRepositoryProvider)
            .removeRole(guestCompany, 'member-1', role),
        throwsArgumentError,
      );
      expect(x.adapter.seen, isEmpty);
    });
  }
  for (final scenario in [
    'view-only',
    'local',
    'guest',
    'inactive',
    'password',
    'foreign-company',
  ]) {
    test('$scenario cannot revoke company imported permissions', () async {
      final actor = switch (scenario) {
        'view-only' => manager(permissions: ['companies:manage']),
        'local' => manager(local: true),
        'guest' => manager(guest: true),
        'inactive' => manager(active: false),
        'password' => manager(password: true),
        _ => const SessionUser(
          id: 'foreign-manager',
          email: '',
          companyRoles: {
            'other': CompanyRoleScope(
              permissions: ['companies:manage', 'users:manage'],
            ),
          },
        ),
      };
      (x.container.read(sessionProvider.notifier) as GuestProbeSession).replace(
        actor,
      );
      await expectLater(
        () => x.container
            .read(companyAdminRepositoryProvider)
            .removeRole(guestCompany, 'member-1', privateRole),
        throwsStateError,
      );
      expect(x.adapter.seen, isEmpty);
      expect(x.db.pendingSyncCount(), 0);
    });
  }
  test('server revocation denial stays an error without local success or offline fallback', () async {
    x.adapter.respond = (request) => ResponseBody.fromString(
      '{"message":"private-denied-detail"}',
      409,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
    await expectLater(
      x.container
          .read(companyAdminRepositoryProvider)
          .removeRole(guestCompany, 'member-1', privateRole),
      throwsA(isA<DioException>()),
    );
    expect(x.adapter.seen, hasLength(1));
    expect(x.db.pendingSyncCount(), 0);
  });
}
