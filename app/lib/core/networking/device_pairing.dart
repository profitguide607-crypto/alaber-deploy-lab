import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../database/local_database.dart';
import '../database/repository_write_scope.dart';
import '../routing/app_preferences.dart';
import '../session/session_providers.dart';
import 'api_client.dart';

class PairedDevice {
  const PairedDevice({
    required this.authority,
    required this.userId,
    required this.companyId,
    required this.programId,
    required this.deviceId,
    required this.token,
  });
  final String authority, userId, companyId, programId, deviceId, token;
  Map<String, String> get headers => {
    'X-Alaber-Program': programId,
    'X-Alaber-Device': deviceId,
    'X-Alaber-Device-Token': token,
  };
  Map<String, String> toJson() => {
    'authority': authority,
    'userId': userId,
    'companyId': companyId,
    'programId': programId,
    'deviceId': deviceId,
    'token': token,
  };
  static PairedDevice parse(
    String encoded, {
    required String authority,
    required String userId,
    required String companyId,
  }) {
    final map = jsonDecode(encoded) as Map;
    if (map['authority'] != authority ||
        map['userId'] != userId ||
        map['companyId'] != companyId ||
        !RegExp(r'^[A-Za-z0-9_-]{43}$')
            .hasMatch(map['token']?.toString() ?? '') ||
        (map['programId']?.toString().isEmpty ?? true) ||
        !RegExp(r'^[A-Za-z0-9:._-]{2,160}$')
            .hasMatch(map['deviceId']?.toString() ?? '')) {
      throw const FormatException('paired_device_scope_invalid');
    }
    return PairedDevice(
      authority: authority,
      userId: userId,
      companyId: companyId,
      programId: map['programId'] as String,
      deviceId: map['deviceId'] as String,
      token: map['token'] as String,
    );
  }
}

class PairedDeviceStore {
  const PairedDeviceStore();
  static const _storage = FlutterSecureStorage();
  String key(String authority, String user, String company) =>
      'alaber.device_pairing.${sha256.convert(utf8.encode('$authority\u0000$user\u0000$company'))}';
  Future<PairedDevice?> read(
    String authority,
    String user,
    String company,
  ) async {
    final value = await _storage.read(key: key(authority, user, company));
    return value == null
        ? null
        : PairedDevice.parse(
            value,
            authority: authority,
            userId: user,
            companyId: company,
          );
  }

  Future<void> write(PairedDevice device) => _storage.write(
    key: key(device.authority, device.userId, device.companyId),
    value: jsonEncode(device.toJson()),
  );
  Future<void> delete(PairedDevice device) => _storage.delete(
    key: key(device.authority, device.userId, device.companyId),
  );
}

final pairedDeviceStoreProvider = Provider<PairedDeviceStore>(
  (ref) => const PairedDeviceStore(),
);
final pairedDeviceProvider = FutureProvider<PairedDevice?>((ref) async {
  final actor = ref.watch(sessionProvider).asData?.value;
  final company = ref.watch(selectedCompanyProvider);
  final authority = ref.watch(networkSettingsProvider).effectiveApiBaseUrl;
  if (actor == null || company == null || actor.isGuest || actor.isLocalOnly) {
    return null;
  }
  return ref
      .watch(pairedDeviceStoreProvider)
      .read(authority, actor.id, company);
});

final devicePairingClientProvider = Provider<DevicePairingClient>(
  DevicePairingClient.new,
);

class DevicePairingClient {
  DevicePairingClient(this.ref);
  final Ref ref;
  bool _claiming = false;
  Future<void> claim(String ticket) async {
    if (_claiming) throw StateError('pairing_in_progress');
    _claiming = true;
    try {
      await runRepositoryWork(ref, () async {
        final actor = ref.read(sessionProvider).asData?.value;
        final company = ref.read(selectedCompanyProvider);
        final settings = ref.read(networkSettingsProvider);
        final authority = requireValidApiBaseUrl(settings.effectiveApiBaseUrl);
        final uri = Uri.parse(authority);
        if (uri.scheme != 'https' &&
            !['127.0.0.1', 'localhost', '::1'].contains(uri.host)) {
          throw StateError('pairing_requires_trusted_tls');
        }
        if (actor == null ||
            company == null ||
            actor.isLocalOnly ||
            actor.isGuest ||
            !actor.isActive ||
            actor.mustChangePassword ||
            !settings.allowsNetwork) {
          throw StateError('pairing_verified_account_required');
        }
        final db = await ref.read(localDatabaseProvider.future);
        bool current() =>
            ref.mounted &&
            identical(ref.read(sessionProvider).asData?.value, actor) &&
            ref.read(selectedCompanyProvider) == company &&
            identical(ref.read(networkSettingsProvider), settings) &&
            !db.isMaintenanceActive &&
            !db.requiresRestoreReview &&
            !db.isClosed;
        if (!current()) throw StateError('pairing_context_changed');
        final dio = ref.read(dioProvider);
        // Bind to the authoritative account, never phone/name/local-owner claims.
        final profile = (await dio.get<Map<String, dynamic>>('/auth/me')).data;
        final serverUser = profile?['user'];
        final roles = profile?['companyRoles'];
        if (!current() ||
            serverUser is! Map ||
            serverUser['id'] != actor.id ||
            roles is! List ||
            !roles.any((r) => r is Map && r['companyId'] == company)) {
          throw StateError('pairing_account_company_mismatch');
        }
        final deviceId = db.deviceId();
        final trimmedTicket = ticket.trim();
        Map<String, dynamic>? result;
        try {
          result = trimmedTicket.isEmpty
              ? null
              : (await dio.post<Map<String, dynamic>>(
                  '/devices/pairing/claim',
                  data: {'token': trimmedTicket, 'deviceId': deviceId},
                )).data;
        } on DioException catch (e) {
          // Legacy pairing flow is absent on the cloud server (404).
          if (e.response?.statusCode != 404) rethrow;
          result = null;
        }
        result ??= (await dio.post<Map<String, dynamic>>(
          '/devices/register',
          data: {
            'programId': settings.programId,
            'deviceId': deviceId,
            'role': 'customer_web',
            'companyId': company,
          },
        )).data;
        if (!current() || result == null) {
          throw StateError('pairing_acknowledgement_invalid');
        }
        final resolvedProgram =
            (result['programId'] as String?) ?? settings.programId;
        final resolvedToken = (result['deviceToken'] as String?) ?? '';
        final paired = PairedDevice.parse(
          jsonEncode({
            'authority': authority,
            'userId': actor.id,
            'companyId': company,
            'programId': resolvedProgram,
            'deviceId': deviceId,
            'token': resolvedToken,
          }),
          authority: authority,
          userId: actor.id,
          companyId: company,
        );
        final storage = ref.read(pairedDeviceStoreProvider);
        await storage.write(paired);
        if (!current()) {
          await storage.delete(paired);
          throw StateError('pairing_context_changed');
        }
        ref.invalidate(pairedDeviceProvider);
      });
    } finally {
      _claiming = false;
    }
  }
}

/// The same Dio and auth/maintenance gates are retained. Never attach a device
/// credential to another authority, company, account or non-sync endpoint.
class PairedDeviceInterceptor extends Interceptor {
  PairedDeviceInterceptor(this.ref);
  final Ref ref;
  @override
  void onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (!options.path.startsWith('/sync/')) return handler.next(options);
    final actor = ref.read(sessionProvider).asData?.value;
    final company = ref.read(selectedCompanyProvider);
    final authority = ref.read(networkSettingsProvider).effectiveApiBaseUrl;
    try {
      if (actor == null || actor.isLocalOnly || company == null) {
        return handler.next(options);
      }
      final paired = await ref
          .read(pairedDeviceStoreProvider)
          .read(authority, actor.id, company);
      if (!ref.mounted ||
          !identical(ref.read(sessionProvider).asData?.value, actor) ||
          ref.read(selectedCompanyProvider) != company ||
          ref.read(networkSettingsProvider).effectiveApiBaseUrl != authority ||
          options.baseUrl != authority) {
        throw StateError('pairing_request_context_changed');
      }
      if (paired != null) options.headers.addAll(paired.headers);
      handler.next(options);
    } catch (_) {
      handler.reject(
        DioException(
          requestOptions: options,
          type: DioExceptionType.cancel,
          error: 'paired_device_unavailable',
        ),
      );
    }
  }
}
