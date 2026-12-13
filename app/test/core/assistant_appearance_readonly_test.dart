import 'dart:convert';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/modules/assistant/domain/assistant_appearance.dart';
import 'package:app/modules/assistant/domain/assistant_intent.dart';
import 'package:app/modules/assistant/infrastructure/assistant_appearance_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'guest_authority_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final persona in AssistantPersona.values) {
    test(
      'UI setting round-trip ${persona.name} has only presentation data',
      () {
        final value = AssistantAppearance(
          x: .25,
          y: .7,
          minimized: true,
          persona: persona,
        );
        final encoded = value.encode();
        final decoded = AssistantAppearance.decode(encoded);
        expect(decoded.x, .25);
        expect(decoded.y, .7);
        expect(decoded.persona, persona);
        expect(decoded.minimized, true);
        expect((jsonDecode(encoded) as Map).keys.toSet(), {
          'schema',
          'x',
          'y',
          'minimized',
          'persona',
        });
      },
    );
  }
  for (final bad in [
    '{broken',
    '{}',
    '[]',
    '{"schema":2}',
    'a' * 513,
    '{"schema":1,"x":-1,"y":0,"minimized":false,"persona":"merchant"}',
    '{"schema":1,"x":0,"y":2,"minimized":false,"persona":"merchant"}',
    '{"schema":1,"x":0,"y":0,"minimized":true,"persona":"owner"}',
    '{"schema":1,"x":"0","y":0,"minimized":true,"persona":"sales"}',
  ]) {
    test(
      'corrupt preference falls back without interpreting privileges ${bad.length}:${bad.hashCode}',
      () {
        final value = AssistantAppearance.decode(bad);
        expect(value.x, 1);
        expect(value.persona, AssistantPersona.customerService);
      },
    );
  }

  group('scope-bound app settings adapter', () {
    late GuestProbeFixture f;
    setUp(() async {
      f = GuestProbeFixture();
      await f.initialize();
      f.account();
    });
    tearDown(() => f.close());
    AssistantAppearanceScope scope() =>
        f.container.read(assistantAppearanceScopeProvider)!;
    AssistantAppearanceController controller() =>
        f.container.read(assistantAppearanceProvider.notifier);
    void changeActor(SessionUser? actor) =>
        (f.container.read(sessionProvider.notifier) as GuestProbeSession)
            .replace(actor);

    test('same user/device reload retains choice with zero outbox or business writes', () {
      final savedScope = scope();
      expect(
        controller().saveFor(
          savedScope,
          const AssistantAppearance(
            x: 0,
            y: .4,
            persona: AssistantPersona.merchant,
            minimized: true,
          ),
        ),
        true,
      );
      f.container.invalidate(assistantAppearanceProvider);
      final restored = f.container.read(assistantAppearanceProvider);
      expect(restored.x, 0);
      expect(restored.y, .4);
      expect(restored.persona, AssistantPersona.merchant);
      expect(restored.minimized, true);
      expect(f.db.pendingSyncCount(), 0);
      expect(f.db.entityRecords('order'), isEmpty);
      expect(f.db.entityRecords('cart_line'), isEmpty);
      expect(f.db.entityRecords('session_user'), isEmpty);
      expect(f.adapter.seen, isEmpty);
    });

    for (final changed in ['user', 'company', 'authority', 'device']) {
      test(
        '$changed switch rejects late save and never shares prior preferences',
        () {
          final before = scope();
          final originalActor = f.actor;
          final settings = f.container.read(networkSettingsProvider);
          final oldDevice = f.db.deviceId();
          expect(
            controller().saveFor(
              before,
              const AssistantAppearance(persona: AssistantPersona.merchant),
            ),
            true,
          );
          switch (changed) {
            case 'user':
              changeActor(
                const SessionUser(
                  id: 'another-account',
                  email: '',
                  isLocalOnly: false,
                ),
              );
            case 'company':
              f.container
                  .read(selectedCompanyProvider.notifier)
                  .select('another-company');
            case 'authority':
              (f.container.read(
                networkSettingsProvider.notifier,
              ) as GuestProbeSettings).replace(
                settings.copyWith(
                  apiBaseUrl: 'https://other.invalid/v1',
                  cloudApiBaseUrl: 'https://other.invalid/v1',
                ),
              );
            case 'device':
              f.db.setSyncMetadata('device_id', 'device-different');
              f.container.invalidate(assistantAppearanceScopeProvider);
          }
          final nextScope = scope();
          expect(nextScope.key, isNot(before.key));
          expect(
            f.container.read(assistantAppearanceProvider).persona,
            AssistantPersona.customerService,
          );
          expect(
            controller().saveFor(before, const AssistantAppearance(x: .5)),
            false,
          );
          expect(f.db.appSetting(nextScope.key), isNull);
          changeActor(originalActor);
          f.container
              .read(selectedCompanyProvider.notifier)
              .select(guestCompany);
          (f.container.read(
            networkSettingsProvider.notifier,
          ) as GuestProbeSettings).replace(settings);
          f.db.setSyncMetadata('device_id', oldDevice);
          f.container.invalidate(assistantAppearanceScopeProvider);
          expect(
            f.container.read(assistantAppearanceProvider).persona,
            AssistantPersona.merchant,
          );
        },
      );
    }

    for (final hold in [
      'maintenance',
      'restore',
      'inactive',
      'password',
      'logout',
      'closed',
    ]) {
      test('$hold rejects preference save without deleting old record', () {
        final before = scope();
        expect(
          controller().saveFor(before, const AssistantAppearance(x: .2)),
          true,
        );
        final old = f.db.appSetting(before.key);
        Object? lease;
        if (hold == 'maintenance') lease = f.db.beginMaintenance();
        if (hold == 'restore') {
          f.db.setSyncMetadata('restore_review_required', 'yes');
        }
        if (hold == 'inactive') {
          changeActor(
            const SessionUser(
              id: 'existing-account-1',
              email: '',
              isLocalOnly: false,
              isActive: false,
            ),
          );
        }
        if (hold == 'password') {
          changeActor(
            const SessionUser(
              id: 'existing-account-1',
              email: '',
              isLocalOnly: false,
              mustChangePassword: true,
            ),
          );
        }
        if (hold == 'logout') changeActor(null);
        if (hold == 'closed') f.db.close();
        expect(
          controller().saveFor(before, const AssistantAppearance(x: .8)),
          false,
        );
        if (lease != null) f.db.endMaintenance(lease);
        if (!f.db.isClosed) expect(f.db.appSetting(before.key), old);
      });
    }

    test(
      'temporary local session saves appearance without persisting login',
      () {
        const localActor = SessionUser(
          id: 'temporary-local-u',
          email: '',
          isLocalOnly: true,
          isLocalAdmin: true,
        );
        changeActor(localActor);
        f.store.put(
          type: 'session_user',
          id: localActor.id,
          payload: localActor.toJson(),
        );
        f.db.setSyncMetadata('local_session_user_id', '');
        final captured = scope();
        expect(
          controller().saveFor(
            captured,
            const AssistantAppearance(x: .1, y: .6),
          ),
          isTrue,
        );
        expect(f.db.syncMetadata('local_session_user_id'), '');
        f.container.invalidate(assistantAppearanceProvider);
        expect(f.container.read(assistantAppearanceProvider).x, .1);
        expect(f.db.pendingSyncCount(), 0);
        expect(f.adapter.seen, isEmpty);
        changeActor(null);
        final saved = f.db.appSetting(captured.key);
        expect(
          controller().saveFor(captured, const AssistantAppearance(x: .8)),
          isFalse,
        );
        expect(f.db.appSetting(captured.key), saved);
      },
    );

    for (final localChange in [
      'missing',
      'inactive',
      'permissions',
      'session',
    ]) {
      test(
        'local account $localChange is revalidated against existing session metadata',
        () {
          const localActor = SessionUser(
            id: 'existing-local-u',
            email: '',
            isLocalOnly: true,
            isLocalAdmin: true,
          );
          changeActor(localActor);
          f.store.put(
            type: 'session_user',
            id: localActor.id,
            payload: localActor.toJson(),
          );
          f.db.setSyncMetadata('local_session_user_id', localActor.id);
          final before = scope();
          expect(
            controller().saveFor(before, const AssistantAppearance(x: .2)),
            true,
          );
          if (localChange == 'missing') {
            f.db.deleteEntity('session_user', localActor.id);
          }
          if (localChange == 'inactive') {
            f.store.put(
              type: 'session_user',
              id: localActor.id,
              payload: {...localActor.toJson(), 'is_active': false},
            );
          }
          if (localChange == 'permissions') {
            f.store.put(
              type: 'session_user',
              id: localActor.id,
              payload: {...localActor.toJson(), 'is_local_admin': false},
            );
          }
          if (localChange == 'session') {
            f.db.setSyncMetadata('local_session_user_id', 'other-local-u');
          }
          final old = f.db.appSetting(before.key);
          expect(
            controller().saveFor(before, const AssistantAppearance(x: .8)),
            false,
          );
          expect(f.db.appSetting(before.key), old);
          expect(f.db.pendingSyncCount(), 0);
        },
      );
    }

    for (final coordinate in [double.nan, double.infinity, -.1, 1.1]) {
      test('reject invalid programmatic coordinate $coordinate', () {
        final before = scope();
        expect(
          controller().saveFor(before, AssistantAppearance(x: coordinate)),
          false,
        );
        expect(f.db.appSetting(before.key), isNull);
      });
    }

    test(
      'snapshot never transfers device UI setting to another workspace',
      () async {
        expect(
          controller().saveFor(
            scope(),
            const AssistantAppearance(persona: AssistantPersona.merchant),
          ),
          true,
        );
        // Native SQLite must open URI mode for the existing snapshot VFS.
        final source = LocalDatabase.inMemoryForTest(
          sqlite3.open(':memory:', uri: true),
        );
        final target = LocalDatabase.inMemoryForTest(
          sqlite3.open(':memory:', uri: true),
        );
        addTearDown(source.close);
        addTearDown(target.close);
        source.setAppSetting(scope().key, f.db.appSetting(scope().key)!);
        final lease = source.beginMaintenance();
        final bytes = await source.runMaintenanceWork(
          lease,
          () async => source.createSqliteBusinessSnapshot(),
        );
        source.endMaintenance(lease);
        final targetLease = target.beginMaintenance();
        await target.runMaintenanceWork(
          targetLease,
          () async => target.restoreSqliteBusinessSnapshot(bytes),
        );
        target.endMaintenance(targetLease);
        expect(target.appSetting(scope().key), isNull);
        expect(target.requiresRestoreReview, true);
        target.close();
      },
    );
  });
}
