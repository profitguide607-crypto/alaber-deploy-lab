import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/repository_write_scope.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/local_offline/local_offline_config.dart';
import '../../core/database/offline_repository_support.dart';
import '../../core/session/session_providers.dart';
import 'connect_models.dart';

class ConnectRepository {
  ConnectRepository(this._ref);

  final Ref _ref;

  Future<OfflineRepositorySupport> get _local async =>
      OfflineRepositorySupport(await _ref.read(localDatabaseProvider.future));

  bool _offline(DioException error) =>
      error.response == null || (error.response?.statusCode ?? 0) >= 500;

  Map<String, dynamic> _withoutStoreApiKey(Map<String, dynamic> value) =>
      Map<String, dynamic>.from(value)..remove('storeApiKey');

  Future<ConnectStatus> status(String id) async {
    try {
      final response = await _ref
          .read(dioProvider)
          .get<Map<String, dynamic>>('/connect/status/$id');
      final payload = response.data ?? <String, dynamic>{};
      (await _local).store.put(
        type: 'connect_status',
        id: id,
        payload: payload,
      );
      return ConnectStatus.fromJson(payload);
    } on DioException catch (error) {
      if (!_offline(error)) rethrow;
      final payload = (await _local).store.get('connect_status', id);
      if (payload == null) rethrow;
      return ConnectStatus.fromJson({...payload, '_offline': true});
    }
  }

  Future<Map<String, dynamic>> saveWhatsApp(
    String id,
    Map<String, dynamic> data,
  ) => _post('/connect/whatsapp/save', {
    ...data,
    'merchantId': id,
  }, 'whatsapp:$id');

  Future<Map<String, dynamic>> saveStore(
    String id,
    Map<String, dynamic> data,
  ) => _post('/connect/store/save', {...data, 'merchantId': id}, 'store:$id');

  Future<Map<String, dynamic>> saveKnowledge(
    String id,
    Map<String, dynamic> data,
  ) => _post('/connect/knowledge/save', {
    ...data,
    'merchantId': id,
  }, 'knowledge:$id');

  /// This is the server's actual test endpoint. There is no separate store
  /// test route in the current controller; store URL reachability is checked
  /// by the server as part of `/connect/store/save`.
  Future<Map<String, dynamic>> testWhatsApp(String id, String phone) => _post(
    '/connect/whatsapp/test',
    {'merchantId': id, 'toPhone': phone},
    'whatsapp-test:$id:$phone',
    queueWhenOffline: false,
  );

  Future<AssistantResponse> chat({
    required String merchantId,
    required String message,
    required String screenName,
    required String customerId,
    String? productId,
  }) async {
    final actor = _ref.read(sessionProvider).asData?.value;
    final warehouse = _ref.read(selectedWarehouseProvider);
    final settings = _ref.read(networkSettingsProvider);
    final db = _ref.read(localDatabaseProvider).asData?.value;
    bool current() =>
        _ref.mounted &&
        !localOfflineReview &&
        db != null &&
        !db.isClosed &&
        !db.isMaintenanceActive &&
        !db.requiresRestoreReview &&
        actor != null &&
        actor.isActive &&
        !actor.mustChangePassword &&
        !actor.isLocalOnly &&
        actor.id == customerId &&
        identical(_ref.read(sessionProvider).asData?.value, actor) &&
        _ref.read(selectedCompanyProvider) == merchantId &&
        _ref.read(selectedWarehouseProvider) == warehouse &&
        _ref.read(networkSettingsProvider).allowsNetwork &&
        _ref.read(networkSettingsProvider).effectiveApiBaseUrl ==
            settings.effectiveApiBaseUrl;
    if (!current() || message.trim().isEmpty || message.length > 8000) {
      throw StateError('assistant_explicit_online_context_required');
    }
    // One explicit send only. Neither a network failure nor server failure is
    // permission to retain conversation content or silently retry after reconnect.
    return runRepositoryWork(_ref, () async {
      final response = await _ref
          .read(dioProvider)
          .post<Map<String, dynamic>>(
            '/assistant/chat',
            data: {
              'merchantId': merchantId,
              'message': message,
              'screenName': screenName,
              'customerId': customerId,
              'productId': ?productId,
            },
            options: Options(followRedirects: false),
          );
      if (!current()) throw StateError('assistant_chat_context_changed');
      return AssistantResponse.fromJson(response.data ?? {});
    }, isAllowed: current);
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body,
    String id, {
    bool queueWhenOffline = true,
  }) async {
    try {
      final response = await _ref
          .read(dioProvider)
          .post<Map<String, dynamic>>(path, data: body);
      final payload = response.data ?? <String, dynamic>{};
      if (path.contains('/save') && !path.contains('/whatsapp/')) {
        final localPayload = path == '/connect/store/save'
            ? _withoutStoreApiKey({...payload, ...body})
            : {...payload, ...body};
        (await _local).store.put(
          type: 'connect_config',
          id: id,
          payload: localPayload,
        );
      }
      return payload;
    } on DioException catch (error) {
      final localBody = path == '/connect/store/save'
          ? _withoutStoreApiKey(body)
          : body;
      if (!_offline(error)) {
        if (path != '/connect/store/save') rethrow;
        throw DioException(
          requestOptions: error.requestOptions.copyWith(data: localBody),
          type: error.type,
          error: 'Store save failed',
        );
      }
      if (!queueWhenOffline || path.contains('/whatsapp/')) {
        throw DioException(
          requestOptions: error.requestOptions,
          error: 'WhatsApp test/save cannot be completed while offline',
          type: DioExceptionType.connectionError,
        );
      }
      return (await _local).pending(
        type: 'connect_config',
        id: id,
        operation: 'connect-save',
        payload: {...localBody, 'local_pending': true},
      );
    }
  }
}

final connectRepositoryProvider = Provider<ConnectRepository>(
  (ref) => ConnectRepository(ref),
);

final connectStatusProvider = FutureProvider.autoDispose
    .family<ConnectStatus, String>(
      (ref, id) => ref.watch(connectRepositoryProvider).status(id),
    );
