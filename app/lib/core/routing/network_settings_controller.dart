part of 'app_preferences.dart';

/// Storage boundary used by the controller; tests may replace it without
/// opening SQLite or enabling a real network. Production uses the same DB.
class NetworkSettingsPersistence {
  NetworkSettingsPersistence(this.ref);
  final Ref ref;

  Future<void> write(
    LocalDatabase expected,
    Map<String, String> values, {
    bool Function()? isCurrent,
  }) async {
    bool current() =>
        identical(ref.read(localDatabaseProvider).asData?.value, expected) &&
        (isCurrent?.call() ?? true);
    if (!current()) {
      throw LocalWriteBlocked('network_settings_workspace_changed');
    }
    await expected.guardDeferredWrites(() async {
      expected.transaction(() {
        if (!current()) {
          throw LocalWriteBlocked('network_settings_workspace_changed');
        }
        for (final item in values.entries) {
          expected.setAppSetting(item.key, item.value);
        }
        for (final item in values.entries) {
          if (expected.appSetting(item.key) != item.value) {
            throw StateError('network_settings_write_not_verified');
          }
        }
      });
    }, isCurrent: current);
  }
}

final networkSettingsPersistenceProvider = Provider<NetworkSettingsPersistence>(
  NetworkSettingsPersistence.new,
);

class NetworkSettingsController extends Notifier<NetworkSettings> {
  Future<void>? _loading;
  int _generation = 0;
  bool _updating = false;

  @override
  NetworkSettings build() {
    final defaults = const NetworkSettings.defaults();
    final generation = ++_generation;
    ref.onDispose(() {
      _generation++;
    });
    _loading = _loadPersisted(defaults, generation);
    // Observe fire-and-forget initialization without turning the original
    // failure into a successful load for waitUntilLoaded() callers.
    unawaited(
      _loading!.then<void>((_) {}, onError: (Object _, StackTrace _) {}),
    );
    return defaults;
  }

  Future<void> waitUntilLoaded() async {
    await _loading;
  }

  Future<void> _loadPersisted(NetworkSettings defaults, int generation) async {
    final database = await ref.read(localDatabaseProvider.future);
    if (_generation != generation) return;
    final mode = database.appSetting('network_mode');
    final syncEnabled = database.appSetting('sync_enabled');
    final baseUrl = database.appSetting('api_base_url');
    final role = database.appSetting('device_role');
    final link = database.appSetting('preferred_sync_link');
    final localUrl = database.appSetting('local_coordinator_url');
    final cloudUrl = database.appSetting('cloud_api_base_url');
    final programId = database.appSetting('program_id');
    final deviceId = database.appSetting('device_id');
    final managed = database.appSetting('managed_by_main_server');
    final parsedMode = NetworkMode.values.where((item) => item.name == mode);
    final parsedRole = DeviceRole.values.where((item) => item.name == role);
    final parsedLink = SyncLink.values.where(
      (item) =>
          item.name == link &&
          (item == SyncLink.automatic || item == SyncLink.localServer),
    );
    state = defaults.copyWith(
      mode: parsedMode.isEmpty ? defaults.mode : parsedMode.first,
      syncEnabled: syncEnabled == 'true',
      // The operating system selects the transport; never inherit a legacy
      // Wi-Fi-only restriction that would disable mobile data.
      syncOnWifiOnly: false,
      apiBaseUrl: _validUrlOrDefault(baseUrl, defaults.apiBaseUrl),
      deviceRole: parsedRole.isEmpty ? defaults.deviceRole : parsedRole.first,
      preferredLink: parsedLink.isEmpty
          ? defaults.preferredLink
          : parsedLink.first,
      localCoordinatorUrl: _validUrlOrDefault(
        localUrl,
        defaults.localCoordinatorUrl,
      ),
      cloudApiBaseUrl: _validUrlOrDefault(cloudUrl, defaults.cloudApiBaseUrl),
      programId: programId == null || programId.trim().isEmpty
          ? defaults.programId
          : programId,
      deviceId: deviceId ?? defaults.deviceId,
      managedByMainServer: managed == 'true',
    );
  }

  Future<void> update(
    NetworkSettings next, {
    bool Function()? isCurrent,
  }) async {
    if (_updating) throw StateError('network_settings_update_in_progress');
    _updating = true;
    final generation = _generation;
    final previous = state;
    try {
      await waitUntilLoaded();
      if (_generation != generation ||
          !identical(previous, state) ||
          !(isCurrent?.call() ?? true)) {
        throw StateError('network_settings_context_changed');
      }
      // Restore tolerates legacy bad values; an explicit new edit must not
      // silently substitute a fallback destination for invalid user input.
      final normalized = next.copyWith(
        syncOnWifiOnly: false,
        apiBaseUrl: requireValidApiBaseUrl(next.apiBaseUrl),
        localCoordinatorUrl: requireValidApiBaseUrl(next.localCoordinatorUrl),
        cloudApiBaseUrl: requireValidApiBaseUrl(next.cloudApiBaseUrl),
        programId: next.programId.trim(),
        deviceId: next.deviceId.trim(),
      );
      final database = await ref.read(localDatabaseProvider.future);
      if (_generation != generation ||
          !(isCurrent?.call() ?? true) ||
          !identical(ref.read(localDatabaseProvider).asData?.value, database)) {
        throw StateError('network_settings_context_changed');
      }
      await ref.read(networkSettingsPersistenceProvider).write(database, {
        'network_mode': normalized.mode.name,
        'sync_enabled': normalized.syncEnabled.toString(),
        'sync_on_wifi_only': 'false',
        'api_base_url': normalized.apiBaseUrl,
        'device_role': normalized.deviceRole.name,
        'preferred_sync_link': normalized.preferredLink.name,
        'local_coordinator_url': normalized.localCoordinatorUrl,
        'cloud_api_base_url': normalized.cloudApiBaseUrl,
        'program_id': normalized.programId,
        'device_id': normalized.deviceId,
        'managed_by_main_server': normalized.managedByMainServer.toString(),
      }, isCurrent: isCurrent);
      if (_generation != generation ||
          !(isCurrent?.call() ?? true) ||
          !identical(ref.read(localDatabaseProvider).asData?.value, database)) {
        throw StateError('network_settings_context_changed');
      }
      // A setting cannot enable a network/sender merely because a tap occurred.
      // Publish only after atomic local commit and read-back succeeded.
      state = normalized;
    } finally {
      _updating = false;
    }
  }

  Future<void> setMode(NetworkMode mode) => update(state.copyWith(mode: mode));
  Future<void> setWifiOnly(bool value) =>
      update(state.copyWith(syncOnWifiOnly: value));

  String _validUrlOrDefault(String? value, String fallback) =>
      normalizeApiBaseUrl(value ?? '') ?? fallback;
}
