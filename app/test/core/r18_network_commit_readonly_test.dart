import 'dart:async';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// No SQLite, financial records or network clients exist in these tests.
class _ReadOnlyDatabase implements LocalDatabase {
  @override
  String? appSetting(String key) => null;
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('no_actual_database_write');
}

class _Persistence extends NetworkSettingsPersistence {
  _Persistence(super.ref);
  Completer<void>? pause;
  bool fail = false;
  int calls = 0;
  Map<String, String>? last;
  @override
  Future<void> write(
    LocalDatabase expected,
    Map<String, String> values, {
    bool Function()? isCurrent,
  }) async {
    calls++;
    last = values;
    if (pause != null) await pause!.future;
    if (!(isCurrent?.call() ?? true)) throw StateError('stale_context');
    if (fail) throw StateError('simulated_local_failure');
  }
}

void main() {
  Future<(ProviderContainer, _Persistence)> ready() async {
    late _Persistence persistence;
    final c = ProviderContainer(
      overrides: [
        localDatabaseProvider.overrideWith((_) async => _ReadOnlyDatabase()),
        networkSettingsPersistenceProvider.overrideWith(
          (ref) => persistence = _Persistence(ref),
        ),
      ],
    );
    addTearDown(c.dispose);
    await c.read(networkSettingsProvider.notifier).waitUntilLoaded();
    persistence = c.read(networkSettingsPersistenceProvider) as _Persistence;
    return (c, persistence);
  }

  test(
    'state is not published before the persistence boundary completes',
    () async {
      final (c, p) = await ready();
      p.pause = Completer<void>();
      final before = c.read(networkSettingsProvider);
      final work = c
          .read(networkSettingsProvider.notifier)
          .update(before.copyWith(programId: 'changed'));
      await Future<void>.delayed(Duration.zero);
      expect(p.calls, 1);
      expect(identical(c.read(networkSettingsProvider), before), isTrue);
      expect(c.read(networkSettingsProvider).allowsNetwork, isFalse);
      expect(c.read(networkSettingsProvider).syncEnabled, isFalse);
      p.pause!.complete();
      await work;
      expect(c.read(networkSettingsProvider).programId, 'changed');
    },
  );
  test(
    'persistence failure leaves previously applied settings unchanged',
    () async {
      final (c, p) = await ready();
      p.fail = true;
      final before = c.read(networkSettingsProvider);
      await expectLater(
        c
            .read(networkSettingsProvider.notifier)
            .update(before.copyWith(deviceId: 'draft')),
        throwsStateError,
      );
      expect(identical(c.read(networkSettingsProvider), before), isTrue);
      expect(c.read(networkSettingsProvider).allowsNetwork, isFalse);
    },
  );
  test(
    'concurrent update is rejected rather than overwriting in-flight state',
    () async {
      final (c, p) = await ready();
      p.pause = Completer<void>();
      final ctrl = c.read(networkSettingsProvider.notifier),
          before = c.read(networkSettingsProvider);
      final first = ctrl.update(before.copyWith(programId: 'one'));
      await expectLater(
        ctrl.update(before.copyWith(programId: 'two')),
        throwsStateError,
      );
      await Future<void>.delayed(Duration.zero);
      expect(p.calls, 1);
      p.pause!.complete();
      await first;
      expect(c.read(networkSettingsProvider).programId, 'one');
    },
  );
  test('unsafe explicit URL rejects without fallback or persistence', () async {
    final (c, p) = await ready();
    final before = c.read(networkSettingsProvider);
    await expectLater(
      c
          .read(networkSettingsProvider.notifier)
          .update(
            before.copyWith(
              cloudApiBaseUrl: 'https://user:secret@example.invalid/v1',
            ),
          ),
      throwsArgumentError,
    );
    expect(p.calls, 0);
    expect(identical(c.read(networkSettingsProvider), before), isTrue);
  });
  test(
    'metadata normalization does not turn on network or synchronization',
    () async {
      final (c, p) = await ready();
      await c
          .read(networkSettingsProvider.notifier)
          .update(
            c
                .read(networkSettingsProvider)
                .copyWith(
                  programId: ' trimmed ',
                  deviceId: ' device ',
                  syncOnWifiOnly: true,
                ),
          );
      expect(p.last!['network_mode'], 'offline');
      expect(p.last!['sync_enabled'], 'false');
      expect(p.last!['sync_on_wifi_only'], 'false');
      expect(p.last!['program_id'], 'trimmed');
      expect(p.last!['device_id'], 'device');
      expect(c.read(networkSettingsProvider).allowsNetwork, isFalse);
    },
  );
  test(
    'controller invalidation cannot publish an old completed write',
    () async {
      final (c, p) = await ready();
      p.pause = Completer<void>();
      final work = c
          .read(networkSettingsProvider.notifier)
          .update(
            c
                .read(networkSettingsProvider)
                .copyWith(programId: 'old-generation'),
          );
      await Future<void>.delayed(Duration.zero);
      c.invalidate(networkSettingsProvider);
      await c.read(networkSettingsProvider.notifier).waitUntilLoaded();
      final expected = expectLater(work, throwsStateError);
      p.pause!.complete();
      await expected;
      expect(
        c.read(networkSettingsProvider).programId,
        isNot('old-generation'),
      );
    },
  );
  test(
    'retry after failure is explicit and uses the original current state',
    () async {
      final (c, p) = await ready();
      p.fail = true;
      final ctrl = c.read(networkSettingsProvider.notifier);
      await expectLater(
        ctrl.update(
          c.read(networkSettingsProvider).copyWith(programId: 'draft'),
        ),
        throwsStateError,
      );
      p.fail = false;
      await ctrl.update(
        c.read(networkSettingsProvider).copyWith(programId: 'reviewed'),
      );
      expect(p.calls, 2);
      expect(c.read(networkSettingsProvider).programId, 'reviewed');
    },
  );
  test('stale caller context is rejected before storage is invoked', () async {
    final (c, p) = await ready();
    final before = c.read(networkSettingsProvider);
    await expectLater(
      c
          .read(networkSettingsProvider.notifier)
          .update(before.copyWith(programId: 'stale'), isCurrent: () => false),
      throwsStateError,
    );
    expect(p.calls, 0);
    expect(identical(c.read(networkSettingsProvider), before), isTrue);
  });
  test(
    'revoked caller context during persistence cannot publish new settings',
    () async {
      final (c, p) = await ready();
      p.pause = Completer<void>();
      var current = true;
      final before = c.read(networkSettingsProvider);
      final work = c
          .read(networkSettingsProvider.notifier)
          .update(
            before.copyWith(programId: 'revoked'),
            isCurrent: () => current,
          );
      await Future<void>.delayed(Duration.zero);
      final rejected = expectLater(work, throwsStateError);
      current = false;
      p.pause!.complete();
      await rejected;
      expect(identical(c.read(networkSettingsProvider), before), isTrue);
      expect(c.read(networkSettingsProvider).allowsNetwork, isFalse);
    },
  );
}
