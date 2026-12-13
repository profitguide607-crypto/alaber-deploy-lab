import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/local_database.dart';
import '../local_offline/local_offline_config.dart';
import '../database/local_entity_store.dart';
import '../database/repository_write_scope.dart';
import '../routing/app_preferences.dart';
import '../session/session_providers.dart';
import '../../features/auth/auth_repository.dart';
import 'native_host_process.dart';
import 'native_host_paths.dart';
import 'native_host_status.dart';
import 'native_host_build_pin.dart';

const nativeHostManifestPin = String.fromEnvironment(
  'ALABER_NATIVE_HOST_MANIFEST_SHA256',
);

final nativeHostBuildPinProvider = FutureProvider<String>(
  (ref) async => nativeHostManifestPin.isNotEmpty
      ? nativeHostManifestPin
      : nativeHostBundledPin(),
);

/// One controller per provider lifetime. Existing network/restore gates remain
/// authoritative. A native process never promotes a local session to server admin.
final nativeHostProcessProvider = Provider<NativeHostProcess>((ref) {
  final process = NativeHostProcess();
  ref.onDispose(() => unawaited(process.stop()));
  return process;
});
final nativeHostProvider = FutureProvider<NativeHostStatus>((ref) async {
  if (localOfflineReview) return const NativeHostStatus('runtime_not_bundled');
  final manifestPin = await ref.watch(nativeHostBuildPinProvider.future);
  if (!ref.mounted) return const NativeHostStatus('context_changed');
  if (manifestPin.isEmpty) return const NativeHostStatus('runtime_not_bundled');
  final settings = ref.watch(networkSettingsProvider);
  final actor = ref.watch(sessionProvider).asData?.value;
  final selectedCompany = ref.watch(selectedCompanyProvider);
  if (actor == null ||
      !actor.isWorkspaceOwner ||
      !actor.isActive ||
      actor.mustChangePassword ||
      !settings.isMainServer ||
      settings.preferredLink != SyncLink.localServer ||
      !settings.allowsNetwork) {
    return const NativeHostStatus('disabled_by_policy');
  }
  final database = await ref.watch(localDatabaseProvider.future);
  bool current() =>
      ref.mounted &&
      identical(ref.read(sessionProvider).asData?.value, actor) &&
      identical(ref.read(localDatabaseProvider).asData?.value, database) &&
      identical(ref.read(networkSettingsProvider), settings) &&
      ref.read(selectedCompanyProvider) == selectedCompany;
  if (!current() ||
      database.isMaintenanceActive ||
      database.requiresRestoreReview) {
    return const NativeHostStatus('workspace_quarantined');
  }
  final persisted = LocalEntityStore(database).get('session_user', actor.id);
  final owner = persisted == null ? null : SessionUser.fromJson(persisted);
  if (owner == null ||
      !owner.isWorkspaceOwner ||
      !owner.isActive ||
      owner.mustChangePassword) {
    return const NativeHostStatus('owner_reverification_required');
  }
  final device = await runRepositoryWork(
    ref,
    () => database.guardDeferredWrites(
      () async => database.deviceId(),
      isCurrent: current,
    ),
  );
  final workspace = sha256
      .convert(utf8.encode('${actor.id}\u0000$device'))
      .toString();
  final process = ref.read(nativeHostProcessProvider);
  ref.onDispose(() => unawaited(process.stop()));
  try {
    final data = await nativeHostDataDirectory(workspace);
    if (!current()) return const NativeHostStatus('context_changed');
    return await process.start(
      capsuleDirectory: nativeHostCapsuleDirectory(),
      manifestSha256: manifestPin,
      dataDirectory: data,
      workspaceId: workspace,
    );
  } catch (_) {
    return const NativeHostStatus('native_runtime_start_failed');
  }
});
