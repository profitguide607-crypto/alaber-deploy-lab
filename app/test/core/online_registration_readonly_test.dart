import 'dart:async';

import 'package:app/core/session/session_providers.dart';
import 'package:app/core/session/session_storage.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/authorization/permission_policy.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'guest_authority_test_support.dart';

class RegistrationStorage extends GuestProbeStorage
    implements LocalCredentialStorage {
  final credentials = <String, String>{};
  bool? persisted;
  @override
  Future<void> write(SessionTokens t, {bool? persist}) async {
    tokens = t;
    persisted = persist;
  }

  @override
  Future<String?> readLocalCredential(String key) async => credentials[key];
  @override
  Future<void> writeLocalCredential(String key, String value) async {
    credentials[key] = value;
  }
}

void main() {
  late GuestProbeFixture f;
  late RegistrationStorage storage;
  setUp(() async {
    storage = RegistrationStorage();
    f = GuestProbeFixture(sessionStorage: storage);
    await f.initialize();
    f.adapter.respond = (o) => f.adapter.jsonResponse(
      o.path == '/auth/register'
          ? {
              'accessToken': 'customer-access-vector',
              'refreshToken': 'customer-refresh-vector',
            }
          : {
              'user': {
                'id': 'network-customer-vector',
                'email': 'buyer@example.test',
                'display_name': 'Customer',
                'status': 'active',
                'login_identifier': 'buyer@example.test',
              },
              'companyRoles': [],
            },
    );
  });
  tearDown(() => f.close());
  Future<void> register({bool consent = true, bool remember = false}) => f
      .container
      .read(sessionProvider.notifier)
      .register(
        displayName: 'Customer',
        email: 'buyer@example.test',
        password: 'public-test-password',
        allowOnline: consent,
        remember: remember,
      );
  test('existing API registration creates independent remote principal and temporary session without cached password', () async {
    await register();
    expect(f.actor!.id, 'network-customer-vector');
    expect(f.actor!.isLocalOnly, isFalse);
    expect(f.actor!.isWorkspaceOwner, isFalse);
    expect(f.actor!.companyRoles, isEmpty);
    expect(storage.persisted, isFalse);
    expect(storage.credentials, isEmpty);
    expect(f.db.syncMetadata('local_session_user_id'), '');
    expect(f.container.read(selectedCompanyProvider), isNull);
    expect(f.container.read(selectedWarehouseProvider), isNull);
    expect(f.adapter.seen.map((r) => r.path), ['/auth/register', '/auth/me']);
    expect(f.adapter.seen.first.headers.containsKey('Authorization'), isFalse);
    for (final route in [
      '/admin/users',
      '/admin/companies',
      '/admin/catalog',
      '/admin/reports',
    ]) {
      expect(
        PermissionPolicy.route(f.actor, route, companyId: guestCompany),
        isFalse,
      );
    }
  });
  test('remember choice caches only the verified principal alias', () async {
    await register(remember: true);
    expect(f.actor!.id, 'network-customer-vector');
    expect(storage.persisted, isTrue);
    expect(storage.credentials.keys, ['buyer@example.test']);
    expect(
      storage.credentials.values.single,
      isNot(contains('public-test-password')),
    );
    expect(
      f.db.syncMetadata('local_session_user_id'),
      'network-customer-vector',
    );
  });
  test(
    'no consent means no network request and no state replacement',
    () async {
      final before = f.actor;
      await expectLater(register(consent: false), throwsStateError);
      expect(f.adapter.seen, isEmpty);
      expect(f.actor, same(before));
    },
  );
  test(
    'another authenticated account must sign out before new registration',
    () async {
      f.account();
      await expectLater(register(), throwsStateError);
      expect(f.adapter.seen, isEmpty);
    },
  );
  test('staff rights unexpectedly returned for a newly registered customer are rejected', () async {
    f.adapter.respond = (o) => f.adapter.jsonResponse(
      o.path == '/auth/register'
          ? {'accessToken': 'new-access', 'refreshToken': 'new-refresh'}
          : {
              'user': {
                'id': 'network-customer-vector',
                'email': 'buyer@example.test',
                'status': 'active',
              },
              'companyRoles': [
                {
                  'companyId': guestCompany,
                  'roles': ['admin'],
                  'permissions': ['users:manage'],
                },
              ],
            },
    );
    await register();
    expect(f.container.read(sessionProvider).hasError, isTrue);
    expect(storage.tokens, isNull);
    expect(f.store.get('session_user', 'network-customer-vector'), isNull);
  });
  test('malformed profile cannot leave accepted tokens behind', () async {
    f.adapter.respond = (o) => f.adapter.jsonResponse(
      o.path == '/auth/register'
          ? {'accessToken': 'new-access', 'refreshToken': 'new-refresh'}
          : {
              'user': {
                'id': 'local-admin',
                'is_local_admin': true,
                'status': 'active',
              },
              'companyRoles': [],
            },
    );
    await register();
    expect(f.container.read(sessionProvider).hasError, isTrue);
    expect(storage.tokens, isNull);
  });
  test(
    'delayed registration cannot replace a different account session',
    () async {
      final entered = Completer<void>(), release = Completer<void>();
      f.adapter.respond = (o) async {
        if (o.path == '/auth/register') {
          entered.complete();
          await release.future;
          return f.adapter.jsonResponse({
            'accessToken': 'late-access',
            'refreshToken': 'late-refresh',
          });
        }
        return f.adapter.jsonResponse({
          'user': {'id': 'network-customer-vector', 'status': 'active'},
          'companyRoles': [],
        });
      };
      final pending = register();
      await entered.future;
      f.account();
      release.complete();
      await pending;
      expect(f.actor!.id, 'existing-account-1');
      expect(storage.tokens?.accessToken, isNot('late-access'));
    },
  );
  test('workspace restore quarantine prevents registration traffic', () async {
    f.db.setSyncMetadata('restore_review_required', 'yes');
    // Use the database's actual restore-review marker contract, not a network fallback.
    await expectLater(register(), throwsStateError);
    expect(f.adapter.seen, isEmpty);
  });
}
