import 'dart:convert';
import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../session/session_providers.dart';
import '../database/local_database.dart';
import '../local_offline/local_offline_config.dart';
import 'dio_sync_transport.dart';
import 'sync_engine.dart';
import 'guest_link_protocol.dart';
import '../session/session_storage.dart';
import 'sync_cursor_scope.dart';
import '../routing/app_preferences.dart';
import '../../features/catalog/catalog_upload_transport.dart';

final syncDataRevisionProvider = NotifierProvider<SyncDataRevision, int>(
  SyncDataRevision.new,
);

class SyncDataRevision extends Notifier<int> {
  @override
  int build() => 0;
  void changed() => state++;
}

final syncEngineProvider = FutureProvider<SyncEngine>((ref) async {
  final actor = ref.watch(sessionProvider).asData?.value;
  final company = ref.watch(selectedCompanyProvider);
  final warehouse = ref.watch(selectedWarehouseProvider);
  final settings = ref.watch(networkSettingsProvider);
  bool current() {
    try {
      return ref.mounted &&
          identical(ref.read(networkSettingsProvider), settings) &&
          identical(ref.read(sessionProvider).asData?.value, actor) &&
          ref.read(selectedCompanyProvider) == company &&
          ref.read(selectedWarehouseProvider) == warehouse;
    } catch (_) {
      return false;
    }
  }

  final database = await ref.watch(localDatabaseProvider.future);
  return SyncEngine(
    database,
    DioSyncTransport(
      ref.watch(dioProvider),
      currentActorId: () =>
          current() && actor?.isLocalOnly != true ? actor?.id : null,
      commerceScopeAllowed: (c, w) =>
          current() && c == company && w == warehouse,
      currentGuestPrincipal: () =>
          current() &&
              !database.isClosed &&
              !database.isMaintenanceActive &&
              !database.requiresRestoreReview
          ? database.visitorPrincipalId()
          : null,
      currentAuthority: () => current() ? settings.effectiveApiBaseUrl : null,
      guestBinding: (scope) async {
        if (!current()) throw StateError('guest_link_context_changed');
        final storage = ref.read(sessionStorageProvider);
        if (storage is! GuestCredentialStorage) return null;
        return (storage as GuestCredentialStorage).readGuestBinding(scope);
      },
      uploadImage: (company, product, file, mime, bytes) =>
          uploadQueuedCatalogImage(ref, company, product, file, mime, bytes),
    ),
    isCurrent: current,
    cursorKey: scopedSyncCursorKey(
      authority: settings.effectiveApiBaseUrl,
      actor: actor?.id ?? '',
      company: company ?? '',
    ),
    canPushOperation: (op) {
      try {
        if (op.entityType == GuestLinkProtocol.entity) {
          final command = GuestLinkProtocol.command(op.payloadJson);
          return current() &&
              actor?.isLocalOnly == false &&
              command['actorId'] == actor?.id &&
              command['companyId'] == company &&
              command['warehouseId'] == warehouse &&
              command['principalId'] == database.visitorPrincipalId() &&
              command['authority'] == settings.effectiveApiBaseUrl;
        }
        final command =
            (jsonDecode(op.payloadJson) as Map)['_commerce_command'];
        if (command is! Map) {
          return true; // legacy is retained by the transport as review-required
        }
        return current() &&
            command['actorId'] == actor?.id &&
            command['companyId'] == company &&
            command['warehouseId'] == warehouse;
      } catch (_) {
        return true;
      }
    },
  );
});

final syncRuntimeProvider = Provider<SyncRuntime>((ref) {
  final engine = ref.watch(syncEngineProvider);
  final user = ref.watch(sessionProvider).asData?.value;
  final signedIn = user != null;
  final settings = ref.watch(networkSettingsProvider);
  final runtime = SyncRuntime(
    engine,
    signedIn: signedIn,
    networkAllowed:
        settings.allowsNetwork &&
        settings.syncEnabled &&
        !localOfflineReview &&
        user?.isActive == true &&
        user?.isGuest != true &&
        user?.mustChangePassword != true &&
        user?.isLocalOnly != true,
    wifiOnly: settings.syncOnWifiOnly,
    onSettled: () {
      if (ref.mounted) ref.read(syncDataRevisionProvider.notifier).changed();
    },
  );
  runtime.start();
  ref.onDispose(runtime.dispose);
  return runtime;
});

class SyncRuntime extends ChangeNotifier {
  SyncRuntime(
    this.engine, {
    required this.signedIn,
    required this.networkAllowed,
    required this.wifiOnly,
    this.onSettled,
  });

  final AsyncValue<SyncEngine> engine;
  final bool signedIn;
  final bool networkAllowed;
  final bool wifiOnly;
  final VoidCallback? onSettled;
  Timer? _timer;
  Timer? _queueTimer;
  Timer? _initialTimer;
  int? _observedRevision;
  bool _started = false;
  bool _disposed = false;
  bool _running = false;
  Future<SyncRunResult?>? _active;
  SyncRunResult? lastResult;
  DateTime? lastRunAt;
  String? lastError;

  bool get isRunning => _running;
  Future<void> waitUntilIdle() async {
    await _active;
  }

  void start() {
    if (_disposed || _started || !signedIn || !networkAllowed) return;
    _started = true;
    // Keep durable-cursor polling for reconnects. This is not a push feed.
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => runNow());
    _initialTimer = Timer(const Duration(milliseconds: 250), runNow);
    _queueTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _checkQueuedChanges(),
    );
  }

  void _checkQueuedChanges() {
    if (_disposed || _active != null || !engine.hasValue) return;
    final database = engine.value!.database;
    if (database.isClosed ||
        database.isMaintenanceActive ||
        database.requiresRestoreReview) {
      return;
    }
    // The revision is only a wake-up hint. Read the existing committed outbox
    // afterwards; never turn local-only entity writes into sync operations.
    final revision = database.businessRevision;
    if (revision == _observedRevision) return;
    _observedRevision = revision;
    if (database.pendingSyncCount() > 0) unawaited(runNow());
  }

  Future<SyncRunResult?> runNow() => _start(null);
  Future<SyncRunResult?> runOperation(String id) => _start(id);
  Future<SyncRunResult?> _start(String? id) {
    if (_disposed ||
        !signedIn ||
        !networkAllowed ||
        !engine.hasValue ||
        engine.value!.database.isClosed ||
        engine.value!.database.isMaintenanceActive ||
        engine.value!.database.requiresRestoreReview) {
      return Future.value(null);
    }
    final active = _active;
    if (active != null) {
      return id == null ? active : active.then((_) => _start(id));
    }
    _running = true;
    final run = Future<SyncRunResult?>.microtask(() => _run(id));
    _active = run;
    return run;
  }

  Future<SyncRunResult?> _run(String? id) async {
    if (!_disposed) {
      notifyListeners();
    }
    try {
      final result = await engine.value!.runOnce(operationId: id);
      lastResult = result;
      if (!_disposed &&
          (result.pushed > 0 || result.pulled > 0 || result.conflicts > 0)) {
        onSettled?.call();
      }
      lastRunAt = DateTime.now();
      lastError = result.failed > 0 ? 'sync_retry_pending' : null;
      if (!_disposed) {
        notifyListeners();
      }
      return result;
    } catch (error) {
      lastRunAt = DateTime.now();
      lastError = error.toString();
      if (!_disposed) {
        notifyListeners();
      }
      return null;
    } finally {
      _active = null;
      _running = false;
      if (!_disposed) {
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _queueTimer?.cancel();
    _initialTimer?.cancel();
    _timer = _queueTimer = _initialTimer = null;
    super.dispose();
  }
}
