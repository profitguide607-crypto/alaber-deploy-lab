import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/local_database.dart';
import '../routing/app_preferences.dart';
import '../local_offline/local_offline_config.dart';

final maintenanceNetworkGateProvider = Provider<MaintenanceNetworkGate>(
  (ref) => MaintenanceNetworkGate(
    () => ref.read(localDatabaseProvider).asData?.value,
    refreshAllowed: () =>
        !localOfflineReview && ref.read(networkSettingsProvider).allowsNetwork,
  ),
);

/// Request generation fence, shared by the normal client and refresh client.
/// Rejects delayed responses even after maintenance has ended/reopened SQLite.
class MaintenanceNetworkGate {
  MaintenanceNetworkGate(this._database, {bool Function()? refreshAllowed})
    : _refreshAllowed = refreshAllowed ?? (() => true);
  final bool Function() _refreshAllowed;
  final LocalDatabase? Function() _database;
  static const _stamp = 'alaber.local_database.network_fence';
  final Set<CancelToken> _transfers = {};
  Completer<void>? _transfersIdle;
  void registerTransfer(CancelToken token) {
    if (context == null) throw StateError('network_maintenance_or_review');
    _transfers.add(token);
  }

  void unregisterTransfer(CancelToken token) {
    _transfers.remove(token);
    if (_transfers.isEmpty) {
      _transfersIdle?.complete();
      _transfersIdle = null;
    }
  }

  void cancelTransfersForMaintenance() {
    for (final token in _transfers.toList()) {
      token.cancel('Workspace maintenance');
    }
  }

  Future<void> waitUntilTransfersIdle() async {
    while (_transfers.isNotEmpty) {
      await (_transfersIdle ??= Completer<void>()).future;
    }
  }

  int _activeAuth = 0;
  Completer<void>? _authIdle;

  Object? get context {
    try {
      final db = _database();
      if (db == null ||
          db.isClosed ||
          db.isMaintenanceActive ||
          db.requiresRestoreReview) {
        return null;
      }
      return db.networkFenceToken;
    } catch (_) {
      return null;
    }
  }

  bool accepts(Object? token) => token != null && identical(token, context);

  bool get allowsRefresh => context != null && _refreshAllowed();

  Interceptor interceptor({bool refreshOnly = false}) => InterceptorsWrapper(
    onRequest: (options, handler) {
      final token = context;
      if ((refreshOnly && !allowsRefresh) ||
          token == null ||
          (options.extra.containsKey(_stamp) &&
              !identical(options.extra[_stamp], token))) {
        return handler.reject(cancelled(options));
      }
      options.extra[_stamp] = token;
      handler.next(options);
    },
    onResponse: (response, handler) {
      if ((refreshOnly && !allowsRefresh) ||
          !accepts(response.requestOptions.extra[_stamp])) {
        return handler.reject(cancelled(response.requestOptions));
      }
      handler.next(response);
    },
    onError: (error, handler) {
      if ((refreshOnly && !allowsRefresh) ||
          !accepts(error.requestOptions.extra[_stamp])) {
        return handler.next(cancelled(error.requestOptions));
      }
      handler.next(error);
    },
  );

  DioException cancelled(RequestOptions options) => DioException(
    requestOptions: options,
    type: DioExceptionType.cancel,
    error: 'Network result rejected: workspace generation changed or maintenance/review is active',
  );

  Future<T> trackAuth<T>(Future<T> Function() action) async {
    _activeAuth++;
    try {
      return await action();
    } finally {
      _activeAuth--;
      if (_activeAuth == 0) {
        _authIdle?.complete();
        _authIdle = null;
      }
    }
  }

  Future<void> waitUntilAuthIdle() async {
    while (_activeAuth != 0) {
      await (_authIdle ??= Completer<void>()).future;
    }
  }
}
