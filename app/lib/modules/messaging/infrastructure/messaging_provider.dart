import '../../../core/local_offline/local_offline_config.dart';

import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../assistant/chat_engine/domain/chat_engine_contract.dart';

import 'dart:convert';

import '../../assistant/chat_engine/infrastructure/remote_engine_mixin.dart';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/local_database.dart';
import '../../../core/database/local_entity_store.dart';
import '../../../core/database/repository_write_scope.dart';
import '../../../core/routing/app_preferences.dart';
import '../../../core/session/session_providers.dart';
import '../../../features/auth/auth_repository.dart';
import '../domain/messaging_models.dart';
import 'local_messaging.dart';

final messagingProvider = FutureProvider<MessagingPort?>((ref) async {
  final actor = ref.watch(sessionProvider).asData?.value,
      company = ref.watch(selectedCompanyProvider);
  if (company == null ||
      actor == null ||
      !actor.isActive ||
      actor.mustChangePassword ||
      !actor.hasPermissionFor(company, 'screen:chat')) {
    return null;
  }
  if (actor.isGuest) {
    if (localOfflineReview ||
        !ref.watch(networkSettingsProvider).allowsNetwork) {
      return null;
    }
    final saved = await const FlutterSecureStorage().read(
      key: 'chat-guest-$company',
    );
    if (saved != null) {
      try {
        final data = jsonDecode(saved) as Map<String, dynamic>;
        final settings = ref.read(networkSettingsProvider);
        final base = Uri.tryParse('${data['base']}');
        bool currentGuest() =>
            ref.mounted &&
            identical(ref.read(sessionProvider).asData?.value, actor) &&
            ref.read(selectedCompanyProvider) == company &&
            ref.read(networkSettingsProvider).allowsNetwork &&
            ref.read(networkSettingsProvider).effectiveApiBaseUrl ==
                data['base'] &&
            ref.read(localDatabaseProvider).asData?.value.isMaintenanceActive !=
                true &&
            ref
                    .read(localDatabaseProvider)
                    .asData
                    ?.value
                    .requiresRestoreReview !=
                true;
        if (base != null &&
            (base.scheme == 'https' ||
                ['localhost', '127.0.0.1', '::1'].contains(base.host)) &&
            settings.effectiveApiBaseUrl == data['base'] &&
            currentGuest() &&
            data['company'] == company &&
            (data['expires_at'] as num) >
                DateTime.now().millisecondsSinceEpoch) {
          final client = Dio(
            BaseOptions(
              baseUrl: '${data['base']}',
              headers: {'Authorization': 'Bearer ${data['access_token']}'},
              followRedirects: false,
            ),
          );
          ref.onDispose(() => client.close(force: true));
          return RemoteMessaging(
            client,
            '${data['user_id']}',
            company,
            currentGuest,
            false,
          );
        }
      } catch (_) {}
    }
  }
  if (!actor.isActive ||
      actor.isGuest ||
      actor.mustChangePassword ||
      !actor.hasPermissionFor(company, 'catalog:read')) {
    return null;
  }
  if (!actor.isLocalOnly) {
    bool current() =>
        ref.mounted &&
        ref.read(localDatabaseProvider).asData?.value.isMaintenanceActive !=
            true &&
        ref.read(localDatabaseProvider).asData?.value.requiresRestoreReview !=
            true &&
        ref.read(networkSettingsProvider).allowsNetwork &&
        identical(ref.read(sessionProvider).asData?.value, actor) &&
        ref.read(selectedCompanyProvider) == company;
    return RemoteMessaging(
      ref.read(dioProvider),
      actor.id,
      company,
      current,
      actor.hasPermissionFor(company, 'companies:manage'),
    );
  }
  final db = await ref.watch(localDatabaseProvider.future);
  final store = LocalEntityStore(db);
  final row = store.get('session_user', actor.id);
  final localFlag = store.get('company', company)?['local_only'];
  if (row == null || (localFlag != true && localFlag != 1)) {
    return null;
  }
  final fingerprint = jsonEncode(SessionUser.fromJson(row).toJson());
  bool current() {
    final remembered = db.isClosed
        ? ''
        : db.syncMetadata('local_session_user_id');
    if (!ref.mounted ||
        db.isClosed ||
        db.isMaintenanceActive ||
        db.requiresRestoreReview ||
        !identical(ref.read(localDatabaseProvider).asData?.value, db) ||
        !identical(ref.read(sessionProvider).asData?.value, actor) ||
        ref.read(selectedCompanyProvider) != company ||
        (remembered != '' && remembered != actor.id)) {
      return false;
    }
    final row = store.get('session_user', actor.id);
    if (row == null) return false;
    final live = SessionUser.fromJson(row);
    return live.isActive &&
        !live.isGuest &&
        !live.mustChangePassword &&
        live.hasPermissionFor(company, 'catalog:read') &&
        live.hasPermissionFor(company, 'screen:chat') &&
        jsonEncode(live.toJson()) == fingerprint;
  }

  Future<T> write<T>(Future<T> Function() action) =>
      runRepositoryWork(ref, action, isAllowed: current);
  return current()
      ? LocalMessaging(store, actor.id, company, current, write)
      : null;
});

/// No offline fallback, cache or auto-flush. The server acknowledgment means
/// stored by the server, never delivered/read by another person or E2EE.
class RemoteMessaging
    with RemoteEngineMixin
    implements MessagingPort, ChatBinaryTransport {
  RemoteMessaging(this.dio, this.user, this.company, this.current, this.manage)
    : _boundBaseUrl = dio.options.baseUrl;
  final Dio dio;
  // A shared client can be reconfigured for another authority. An existing
  // conversation must never silently follow that change, including attachments.
  final String _boundBaseUrl;
  Uri? _engineBase;
  @override
  Uri get engineBase => _engineBase ?? Uri.parse(_boundBaseUrl);
  @override
  final String user;
  final String company;
  final bool Function() current;
  final bool manage;
  @override
  bool get local => false;
  @override
  bool get valid => current() && dio.options.baseUrl == _boundBaseUrl;
  @override
  bool get canManage => valid && manage;

  void _checkTransport() {
    if (!valid) throw StateError('messaging_scope_changed');
    final url = Uri.tryParse(_boundBaseUrl);
    final loopback =
        url != null &&
        url.scheme == 'http' &&
        ['localhost', '127.0.0.1', '::1'].contains(url.host);
    if (url == null ||
        !url.hasAuthority ||
        url.host.isEmpty ||
        url.userInfo.isNotEmpty ||
        (url.scheme != 'https' && !loopback)) {
      throw StateError('messaging_tls_required');
    }
  }

  String get root => '/companies/${Uri.encodeComponent(company)}/messages';
  @override
  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? data,
  }) async {
    _checkTransport();
    final response = await dio.request<dynamic>(
      '$root$path',
      data: data,
      options: Options(method: method, followRedirects: false),
    );
    if (!valid) throw StateError('messaging_scope_changed');
    _engineBase = response.realUri;
    return response.data;
  }

  @override
  Future<Uint8List> engineBytes(String path) async {
    _checkTransport();
    final result = await dio.get<List<int>>(
      '$root/engine/$path',
      options: Options(
        responseType: ResponseType.bytes,
        followRedirects: false,
      ),
    );
    if (!valid) throw StateError('scope');
    return Uint8List.fromList(result.data!);
  }

  @override
  Future<void> engineUpload(String path, Uint8List bytes) async {
    _checkTransport();
    await dio.put<void>(
      '$root/engine/$path',
      data: bytes,
      options: Options(
        contentType: 'application/octet-stream',
        followRedirects: false,
        headers: {'Content-Length': bytes.length},
      ),
    );
    if (!valid) throw StateError('scope');
  }

  List<Map<String, dynamic>> rows(dynamic data) =>
      (data as List).map((r) => Map<String, dynamic>.from(r as Map)).toList();
  @override
  Future<List<ChatRoom>> rooms() async =>
      rows(await request('/engine/rooms')).map(ChatRoom.fromJson).toList();
  @override
  Future<List<ChatPerson>> agents() async =>
      rows(await request('/agents')).map(ChatPerson.fromJson).toList();
  @override
  Future<List<ChatPerson>> candidates() async =>
      rows(await request('/candidates')).map(ChatPerson.fromJson).toList();
  @override
  Future<List<ChatMessage>> messages(String room) async =>
      rows(await request('/${Uri.encodeComponent(room)}/texts'))
          .map((r) => ChatMessage.fromJson(r, local: false))
          .toList();
  @override
  Future<String> create(
    String title,
    String kind,
    List<String> invitees,
  ) async {
    final result = await request(
      '',
      method: 'POST',
      data: {
        'title': chatText(title, max: 80),
        'kind': kind,
        'invitees': invitees,
      },
    );
    return '${result['id']}';
  }

  @override
  Future<void> accept(String room) async {
    await request('/${Uri.encodeComponent(room)}/accept', method: 'POST');
  }

  @override
  Future<void> leave(String room) async {
    await request('/${Uri.encodeComponent(room)}/leave', method: 'POST');
  }

  @override
  Future<void> send(String room, String body, String nonce) async {
    await request(
      '/${Uri.encodeComponent(room)}/texts',
      method: 'POST',
      data: {'body': chatText(body), 'nonce': chatText(nonce, max: 80)},
    );
  }

  @override
  Future<void> label(String room, String value) async {
    await request(
      '/${Uri.encodeComponent(room)}/label',
      method: 'PUT',
      data: {'label': value},
    );
  }

  @override
  Future<void> enroll(
    String user,
    String publicName,
    String phone,
    bool active,
  ) async {
    await request(
      '/agents/${Uri.encodeComponent(user)}',
      method: 'PUT',
      data: {'name': publicName, 'phone': phone, 'active': active},
    );
  }
}
