import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/core/session/session_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'device_identity_test_support.dart';

class _Offline extends NetworkSettingsController {
  @override
  NetworkSettings build() => const NetworkSettings.defaults();
  @override
  Future<void> waitUntilLoaded() async {}
}

class _Storage implements SessionStorage, LocalCredentialStorage {
  SessionTokens? tokens;
  final local = <String, String>{};
  @override
  Future<SessionTokens?> read() async => tokens;
  @override
  Future<void> write(SessionTokens value, {bool? persist}) async {
    tokens = value;
  }

  @override
  Future<void> clear() async {
    tokens = null;
  }

  @override
  Future<String?> readLocalCredential(String id) async => local[id];
  @override
  Future<void> writeLocalCredential(String id, String value) async {
    local[id] = value;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final remember in [true, false]) {
    test(
      'reopening ${remember ? 'remembered' : 'temporary'} customer session never bypasses a new device proof',
      () async {
        final model = IdentityFixture(), storage = _Storage();
        ProviderContainer open() => ProviderContainer(
          overrides: [
            localDatabaseProvider.overrideWith((_) async => model.db),
            networkSettingsProvider.overrideWith(_Offline.new),
            sessionStorageProvider.overrideWithValue(storage),
            identityDeviceKeysProvider.overrideWithValue(model.keys),
            identityTrustStoreProvider.overrideWithValue(model.trust),
          ],
        );
        var container = open();
        try {
          expect(await container.read(sessionProvider.future), isNull);
          final enrollment = await container
              .read(sessionProvider.notifier)
              .enrollDeviceIdentity(
                name: 'Local customer vector',
                contact: 'buyer@example.test',
              );
          await container
              .read(sessionProvider.notifier)
              .signInWithDeviceIdentity(enrollment.user.id, remember: remember);
          expect(
            container.read(sessionProvider).asData!.value!.id,
            enrollment.user.id,
          );
          container.dispose();
          container = open();
          expect(await container.read(sessionProvider.future), isNull);
          expect(
            container.read(sessionProvider.notifier).rememberedDeviceContact,
            remember ? 'buyer@example.test' : null,
          );
          expect(
            LocalEntityStore(model.db).get('session_user', enrollment.user.id),
            isNotNull,
          );
          final before = model.keys.messages.length;
          await container
              .read(sessionProvider.notifier)
              .signInWithDeviceIdentity(enrollment.user.id, remember: remember);
          expect(model.keys.messages.length, before + 1);
          expect(
            container.read(sessionProvider).asData!.value!.isWorkspaceOwner,
            isFalse,
          );
        } finally {
          container.dispose();
          model.close();
        }
      },
    );
  }
}
