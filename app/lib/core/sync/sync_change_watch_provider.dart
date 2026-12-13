import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/local_database.dart';
import '../local_offline/local_offline_config.dart';
import '../networking/device_pairing.dart';
import '../networking/maintenance_network_gate.dart';
import '../routing/app_preferences.dart';
import '../session/session_providers.dart';
import 'sync_change_watch.dart';
import 'sync_providers.dart';

/// One optional near-real-time hint channel per live authenticated scope. Local
/// owners are NOT promoted to server identities. Legacy periodic sync remains.
final syncChangeWatchProvider = Provider<SyncChangeWatch?>((ref) {
  final runtime = ref.watch(syncRuntimeProvider);
  final actor = ref.watch(sessionProvider).asData?.value;
  final company = ref.watch(selectedCompanyProvider);
  final settings = ref.watch(networkSettingsProvider);
  final paired = ref.watch(pairedDeviceProvider).asData?.value;
  final engine = runtime.engine.asData?.value;
  if (localOfflineReview ||
      !runtime.networkAllowed ||
      actor == null ||
      actor.isLocalOnly ||
      company == null ||
      paired == null ||
      engine == null ||
      paired.userId != actor.id ||
      paired.companyId != company ||
      paired.authority != settings.effectiveApiBaseUrl) {
    return null;
  }
  final uri = Uri.parse(paired.authority);
  if (uri.scheme != 'https' &&
      !['localhost', '127.0.0.1', '::1'].contains(uri.host)) {
    return null;
  }
  final gate = ref.watch(maintenanceNetworkGateProvider);
  final dio = ref.watch(dioProvider);
  bool current() =>
      ref.mounted &&
      identical(ref.read(sessionProvider).asData?.value, actor) &&
      ref.read(selectedCompanyProvider) == company &&
      identical(ref.read(networkSettingsProvider), settings) &&
      !engine.database.isClosed &&
      !engine.database.isMaintenanceActive &&
      !engine.database.requiresRestoreReview &&
      gate.context != null;
  final watch = SyncChangeWatch(
    allowed: current,
    cursor: () => engine.database.syncMetadata(engine.cursorKey) ?? '0',
    synchronize: () async {
      await runtime.runNow();
    },
    waitForChange: (cursor, cancel) async {
      final fence = gate.context;
      gate.registerTransfer(cancel);
      try {
        final response = await dio.get<Map<String, dynamic>>(
          '/sync/wait',
          queryParameters: {'deviceId': paired.deviceId, 'cursor': cursor},
          cancelToken: cancel,
          options: Options(receiveTimeout: const Duration(seconds: 35)),
        );
        if (!current() || !gate.accepts(fence)) {
          throw StateError('sync_wait_context_changed');
        }
        final body = response.data;
        if (body?['changed'] is! bool || body?['cursor'] != cursor) {
          throw const FormatException('sync_wait_hint_invalid');
        }
        // A hint can only wake the existing pull; it cannot advance a cursor.
        return body!['changed'] as bool;
      } finally {
        gate.unregisterTransfer(cancel);
      }
    },
  );
  ref.onDispose(watch.dispose);
  watch.start();
  return watch;
});
