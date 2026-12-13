import 'dart:convert';

import 'package:app/core/networking/native_host_process.dart';
import 'package:app/core/networking/native_host_provider.dart';
import 'package:app/core/networking/native_host_status.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/account/native_identity_import_service.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'guest_authority_test_support.dart';
import 'workspace_scope_test_support.dart';

class NativeIdentityProbeProcess extends NativeHostProcess {
  final List<Map<String, dynamic>> requests = [];
  Future<Map<String, dynamic>> Function(Map<String, dynamic>, void Function())?
  respond;
  @override
  Future<Map<String, dynamic>> importIdentity(
    Map<String, dynamic> payload, {
    required void Function() assertCurrent,
  }) async {
    assertCurrent();
    requests.add(Map<String, dynamic>.from(payload));
    if (respond != null) return respond!(payload, assertCurrent);
    return receipt(payload);
  }

  Map<String, dynamic> receipt(Map<String, dynamic> payload) {
    final manifest = jsonDecode(payload['manifestJson'] as String) as Map;
    return {
      'protocol': 'native-identity-import-v1',
      'workspace_id': manifest['workspaceId'],
      'owner_user_id': manifest['ownerId'],
      'operation_id': payload['operationId'],
      'request_hash': payload['requestHash'],
      'imported_users': (manifest['users'] as List).length,
      'imported_contacts': (manifest['users'] as List).length,
      'identity_imported': true,
      'grants_permissions': false,
      'business_data_imported': false,
      'authority_activated': false,
      'phone_ownership_verified': false,
    };
  }

  @override
  Future<void> stop() async {}
}

class NativeIdentityFixture {
  late final scope = WorkspaceScopeFixture(
    extraOverrides: [
      nativeHostProcessProvider.overrideWithValue(process),
      nativeHostProvider.overrideWith(
        (ref) async => const NativeHostStatus(
          'running_quarantined',
          runtimeVerified: true,
        ),
      ),
    ],
  );
  final process = NativeIdentityProbeProcess();
  Future<void> initialize() async {
    // Construct a child container with explicit native test overrides while
    // keeping the existing DB, session, secure store and source guards.
    await scope.initialize();
    (container.read(sessionProvider.notifier) as GuestProbeSession).replace(
      SessionUser.fromJson(scope.store.get('session_user', localScopeOwner)!),
    );
    (container.read(networkSettingsProvider.notifier) as GuestProbeSettings)
        .replace(
          container
              .read(networkSettingsProvider)
              .copyWith(preferredLink: SyncLink.localServer),
        );
  }

  ProviderContainer get container => scope.f.container;
  NativeIdentityImporter get service =>
      container.read(nativeIdentityImportProvider);
  void close() => scope.close();
}
