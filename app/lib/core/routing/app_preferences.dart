import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/local_database.dart';
import '../database/local_entity_store.dart';
import '../networking/api_client.dart';

part 'network_settings_controller.dart';

const _defaultApiBaseUrl = apiBaseUrl;

enum NetworkMode { offline, hybrid, onlineOnly }

enum DeviceRole { mainServer, terminal, customerWeb, employeeWeb }

enum SyncLink { automatic, localServer, wifi, mobileData, bluetooth }

class NetworkSettings {
  const NetworkSettings({
    required this.mode,
    required this.syncEnabled,
    required this.syncOnWifiOnly,
    required this.apiBaseUrl,
    required this.deviceRole,
    required this.preferredLink,
    required this.localCoordinatorUrl,
    required this.cloudApiBaseUrl,
    required this.programId,
    required this.deviceId,
    required this.managedByMainServer,
  });
  const NetworkSettings.defaults()
    // Web starts online; persisted settings still take precedence.
    : mode = kIsWeb ? NetworkMode.onlineOnly : NetworkMode.hybrid,
      syncEnabled = false,
      syncOnWifiOnly = false,
      apiBaseUrl = _defaultApiBaseUrl,
      deviceRole = kIsWeb ? DeviceRole.customerWeb : DeviceRole.mainServer,
      preferredLink = SyncLink.automatic,
      localCoordinatorUrl = 'http://127.0.0.1:3000/v1',
      cloudApiBaseUrl = _defaultApiBaseUrl,
      programId = 'alaber',
      deviceId = '',
      managedByMainServer = false;
  final NetworkMode mode;
  final bool syncEnabled;
  bool get automaticSyncEnabled =>
      allowsNetwork &&
      (syncEnabled || (kIsWeb && mode == NetworkMode.onlineOnly));
  final bool syncOnWifiOnly;
  final String apiBaseUrl;
  final DeviceRole deviceRole;
  final SyncLink preferredLink;
  final String localCoordinatorUrl;
  final String cloudApiBaseUrl;
  final String programId;
  final String deviceId;
  final bool managedByMainServer;
  bool get allowsNetwork => mode != NetworkMode.offline;
  bool get isOfflineFirst => mode != NetworkMode.onlineOnly;
  bool get isMainServer => deviceRole == DeviceRole.mainServer;
  bool get usesLocalCoordinator =>
      preferredLink == SyncLink.localServer ||
      (!isMainServer &&
          (deviceRole == DeviceRole.terminal || managedByMainServer));

  /// The endpoint used by network requests. Terminals never fall back to the
  /// cloud endpoint; the main server is the only cloud gateway.
  String get effectiveApiBaseUrl {
    if (usesLocalCoordinator) {
      return normalizeApiBaseUrl(localCoordinatorUrl) ??
          const NetworkSettings.defaults().localCoordinatorUrl;
    }
    if (isMainServer ||
        deviceRole == DeviceRole.customerWeb ||
        deviceRole == DeviceRole.employeeWeb) {
      return normalizeApiBaseUrl(cloudApiBaseUrl) ??
          normalizeApiBaseUrl(apiBaseUrl) ??
          const NetworkSettings.defaults().cloudApiBaseUrl;
    }
    return normalizeApiBaseUrl(apiBaseUrl) ??
        const NetworkSettings.defaults().apiBaseUrl;
  }

  String get effectiveApiBaseUrlSource {
    if (usesLocalCoordinator) return 'localCoordinatorUrl';
    final usesCloud =
        isMainServer ||
        deviceRole == DeviceRole.customerWeb ||
        deviceRole == DeviceRole.employeeWeb;
    if (usesCloud && normalizeApiBaseUrl(cloudApiBaseUrl) != null) {
      return 'cloudApiBaseUrl';
    }
    return normalizeApiBaseUrl(apiBaseUrl) != null
        ? 'apiBaseUrl'
        : 'cloudApiBaseUrl';
  }

  NetworkSettings copyWith({
    NetworkMode? mode,
    bool? syncEnabled,
    bool? syncOnWifiOnly,
    String? apiBaseUrl,
    DeviceRole? deviceRole,
    SyncLink? preferredLink,
    String? localCoordinatorUrl,
    String? cloudApiBaseUrl,
    String? programId,
    String? deviceId,
    bool? managedByMainServer,
  }) => NetworkSettings(
    mode: mode ?? this.mode,
    syncEnabled: syncEnabled ?? this.syncEnabled,
    syncOnWifiOnly: syncOnWifiOnly ?? this.syncOnWifiOnly,
    apiBaseUrl: apiBaseUrl ?? this.apiBaseUrl,
    deviceRole: deviceRole ?? this.deviceRole,
    preferredLink: preferredLink ?? this.preferredLink,
    localCoordinatorUrl: localCoordinatorUrl ?? this.localCoordinatorUrl,
    cloudApiBaseUrl: cloudApiBaseUrl ?? this.cloudApiBaseUrl,
    programId: programId ?? this.programId,
    deviceId: deviceId ?? this.deviceId,
    managedByMainServer: managedByMainServer ?? this.managedByMainServer,
  );
}

final networkSettingsProvider =
    NotifierProvider<NetworkSettingsController, NetworkSettings>(
      NetworkSettingsController.new,
    );

final localeProvider = NotifierProvider<LocaleController, Locale>(
  LocaleController.new,
);

class LocaleController extends Notifier<Locale> {
  @override
  Locale build() => const Locale('ar');
  void toggle() => state = Locale(state.languageCode == 'ar' ? 'en' : 'ar');
}

final selectedCompanyProvider =
    NotifierProvider<SelectedCompanyController, String?>(
      SelectedCompanyController.new,
    );

class SelectedCompanyController extends Notifier<String?> {
  @override
  String? build() {
    // A failed workspace open leaves the selection unavailable, not invented.
    // Authentication still receives and displays the original workspace error.
    _initialRestore = _restore().catchError((Object _, StackTrace _) {});
    unawaited(_initialRestore);
    return null;
  }

  Future<void>? _initialRestore;
  Future<void> waitUntilLoaded() => _initialRestore ?? Future<void>.value();
  bool _selectionChanged = false;

  Future<void> _restore() async {
    final database = await ref.read(localDatabaseProvider.future);
    final saved = database.appSetting('selected_company_id');
    if (!_selectionChanged &&
        state == null &&
        saved != null &&
        saved.isNotEmpty) {
      state = saved;
      return;
    }
    if (_selectionChanged || state != null) return;
    // لا اختيار محفوظ: يُشتق من أول شركة حقيقية في القاعدة بدل البقاء null،
    // وإلا بقي المتجر بلا شركة والسلة معطّلة بلا سبب ظاهر للمستخدم.
    try {
      final store = LocalEntityStore(database);
      for (final row in store.list('company')) {
        final id = row['id']?.toString();
        if (id != null && id.trim().isNotEmpty) {
          state = id;
          database.setAppSetting('selected_company_id', id);
          return;
        }
      }
    } catch (_) {
      // تبقى القيمة null وتتعامل الواجهة معها.
    }
  }

  void select(String? id) {
    _selectionChanged = true;
    state = id;
    unawaited(_persistSelection('selected_company_id', id));
  }

  Future<void> _persistSelection(String key, String? id) async {
    try {
      final database = await ref.read(localDatabaseProvider.future);
      database.setAppSetting(key, id ?? '');
    } catch (_) {
      // The selection is still usable for the current process if storage fails.
    }
  }
}

final selectedWarehouseProvider =
    NotifierProvider<SelectedWarehouseController, String?>(
      SelectedWarehouseController.new,
    );

class SelectedWarehouseController extends Notifier<String?> {
  @override
  String? build() {
    // A failed workspace open leaves the selection unavailable, not invented.
    // Authentication still receives and displays the original workspace error.
    unawaited(_restore().catchError((Object _, StackTrace _) {}));
    return null;
  }

  bool _selectionChanged = false;

  Future<void> _restore() async {
    final database = await ref.read(localDatabaseProvider.future);
    final saved = database.appSetting('selected_warehouse_id');
    if (!_selectionChanged &&
        state == null &&
        saved != null &&
        saved.isNotEmpty) {
      state = saved;
      return;
    }
    if (_selectionChanged || state != null) return;
    // مستودع افتراضي من سجلات المستودعات الفعلية للشركة، وإلا يُنشأ سجل
    // مستودع حقيقي واحد. بلا هذا تبقى السلة بلا مستودع فتُعطَّل الإضافة.
    try {
      final store = LocalEntityStore(database);
      final company = ref.read(selectedCompanyProvider);
      final rows = <Map<String, dynamic>>[
        ...store.list('warehouse'),
        ...store.list('warehouses'),
      ];
      for (final row in rows) {
        final owner = (row['company_id'] ?? row['_company'])?.toString();
        if (company != null && owner != null && owner != company) continue;
        final id = row['id']?.toString();
        if (id != null && id.trim().isNotEmpty) {
          state = id;
          database.setAppSetting('selected_warehouse_id', id);
          return;
        }
      }
    } catch (_) {
      // تبقى القيمة null.
    }
  }

  void select(String? id) {
    _selectionChanged = true;
    state = id;
    unawaited(_persistSelection('selected_warehouse_id', id));
  }

  Future<void> _persistSelection(String key, String? id) async {
    try {
      final database = await ref.read(localDatabaseProvider.future);
      database.setAppSetting(key, id ?? '');
    } catch (_) {
      // The selection is still usable for the current process if storage fails.
    }
  }
}
