import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:app/core/authorization/visitor_identity.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/core/networking/auth_interceptor.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/guest_authority_binding.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/core/session/session_storage.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:sqlite3/sqlite3.dart';

// Public test vectors only. Identity metadata + mock transport; NO business rows.
const guestIssuer = 'https://guest-issuer.invalid/v1';
const guestCompany = 'server-company';
const guestWarehouse = 'server-warehouse';
final guestPublicToken = 'g' * 43;

class GuestProbeStorage implements SessionStorage, GuestCredentialStorage {
  final records = <String, String>{};
  SessionTokens? tokens = const SessionTokens(
    authority: guestIssuer,
    accessToken: 'public-account-vector',
    refreshToken: 'public-refresh-vector',
  );
  int writes = 0, clears = 0;
  Object? bindingReadFailure;
  Completer<void>? writeGate, readGate, writeEntered;
  @override
  Future<SessionTokens?> read() async => tokens;
  @override
  Future<void> write(SessionTokens value, {bool? persist}) async =>
      tokens = value;
  @override
  Future<void> clear() async {
    tokens = null;
    clears++;
  }

  @override
  Future<GuestAuthorityBinding?> readGuestBinding(
    GuestBindingScope scope,
  ) async {
    await readGate?.future;
    if (bindingReadFailure != null) throw bindingReadFailure!;
    final value = records[scope.storageScope];
    return value == null ? null : GuestAuthorityBinding.parse(value, scope);
  }

  @override
  Future<void> writeGuestBinding(GuestAuthorityBinding binding) async {
    writeEntered?.complete();
    await writeGate?.future;
    records[binding.scope.storageScope] = binding.encode();
    writes++;
  }
}

class GuestProbeSettings extends NetworkSettingsController {
  @override
  NetworkSettings build() => const NetworkSettings.defaults().copyWith(
    mode: NetworkMode.hybrid,
    cloudApiBaseUrl: guestIssuer,
    apiBaseUrl: guestIssuer,
  );
  @override
  Future<void> waitUntilLoaded() async {}
  void replace(NetworkSettings value) => state = value;
}

class GuestProbeSession extends SessionController {
  GuestProbeSession(this.initial);
  final SessionUser initial;
  @override
  Future<SessionUser?> build() async => initial;
  void replace(SessionUser? actor) => state = AsyncData(actor);
}

class GuestProbeAdapter implements HttpClientAdapter {
  final List<RequestOptions> seen = [];
  FutureOr<ResponseBody> Function(RequestOptions)? respond;
  late GuestProbeFixture fixture;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    seen.add(options);
    if (respond != null) return respond!(options);
    return jsonResponse(defaultBody(options));
  }

  Map<String, dynamic> defaultBody(RequestOptions o) => switch (o.path) {
    '/guest/sessions' => {
      if (o.method == 'POST') 'sessionToken': guestPublicToken,
      if (o.method == 'GET') ...{
        'phone_ownership_verified': false,
        'grants_permissions': false,
      },
      'guestSessionId': 'server-guest-1',
      'companyId': guestCompany,
      'warehouseId': guestWarehouse,
      'expiresAt': fixture.expiry,
    },
    '/guest/link/capabilities' => {
      'protocol': 'guest-account-link-v1',
      'owner_contract': 'guest-link-owner-v1',
      'owner_user_id': fixture.actor?.id,
      'expectedOwnerUserIdRequired': true,
      'durable_receipt_replay': true,
      'grants_permissions': false,
      'phone_ownership_verified': false,
    },
    '/guest/link' => {
      'linked': true,
      'protocol': 'guest-account-link-v1',
      'owner_user_id': fixture.actor?.id,
      'guest_session_id': 'server-guest-1',
      'company_id': guestCompany,
      'warehouse_id': guestWarehouse,
      'operation_id': o.headers['Idempotency-Key'],
      'adopted_cart_lines': 0,
      'linked_order_count': 0,
      'cartRevision': 'c' * 64,
      'phone_ownership_verified': false,
      'grants_permissions': false,
    },
    '/auth/me' => {
      'user': {'id': fixture.actor?.id, 'status': 'active'},
      'companyRoles': [],
    },
    '/guest/link/preview' => {
      'protocol': 'guest-account-link-v1',
      'guest_session_id': 'server-guest-1',
      'owner_user_id': fixture.actor?.id,
      'company_id': guestCompany,
      'warehouse_id': guestWarehouse,
      'cartRevision': 'a' * 64,
      'guestRevision': 'b' * 64,
      'guest_item_count': 0,
      'guest_order_count': 0,
      'merged_quantities': [],
      'phone_ownership_verified': false,
      'grants_permissions': false,
    },
    _ => throw StateError('unexpected_request_in_identity_only_test'),
  };
  ResponseBody jsonResponse(Map<String, dynamic> body, [int status = 200]) =>
      ResponseBody.fromString(
        jsonEncode(body),
        status,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
  @override
  void close({bool force = false}) {}
}

class GuestProbeFixture {
  GuestProbeFixture({
    GuestProbeStorage? sessionStorage,
    List<Override> extraOverrides = const [],
  }) : storage = sessionStorage ?? GuestProbeStorage() {
    store.put(
      type: 'company',
      id: guestCompany,
      payload: {'id': guestCompany, 'is_active': true, 'local_only': false},
    );
    store.put(
      type: 'warehouse',
      id: guestWarehouse,
      payload: {
        'id': guestWarehouse,
        'company_id': guestCompany,
        'is_active': true,
      },
    );
    final initial = VisitorIdentity(store).session();
    adapter.fixture = this;
    dio = Dio(BaseOptions(baseUrl: guestIssuer))..httpClientAdapter = adapter;
    container = ProviderContainer(
      overrides: [
        localDatabaseProvider.overrideWith((ref) async => db),
        networkSettingsProvider.overrideWith(GuestProbeSettings.new),
        sessionProvider.overrideWith(() => GuestProbeSession(initial)),
        sessionStorageProvider.overrideWithValue(storage),
        dioProvider.overrideWithValue(dio),
        ...extraOverrides,
      ],
    );
    dio.interceptors.add(
      AuthInterceptor(
        dio: dio,
        baseUrl: guestIssuer,
        baseUrlResolver: () =>
            container.read(networkSettingsProvider).effectiveApiBaseUrl,
        storage: storage,
      ),
    );
  }
  final raw = sqlite3.openInMemory();
  late final db = LocalDatabase.inMemoryForTest(raw);
  late final store = LocalEntityStore(db);
  final GuestProbeStorage storage;
  final adapter = GuestProbeAdapter();
  final expiry = DateTime.now()
      .toUtc()
      .add(const Duration(hours: 1))
      .toIso8601String();
  late final Dio dio;
  late final ProviderContainer container;
  SessionUser? get actor => container.read(sessionProvider).asData?.value;
  GuestBindingScope get scope => GuestBindingScope(
    authority: guestIssuer,
    principalId: db.visitorPrincipalId(),
    companyId: guestCompany,
    warehouseId: guestWarehouse,
  );
  Future<void> initialize() async {
    await container.read(localDatabaseProvider.future);
    await container.read(sessionProvider.future);
    container.read(selectedCompanyProvider.notifier).select(guestCompany);
    container.read(selectedWarehouseProvider.notifier).select(guestWarehouse);
  }

  void account() =>
      (container.read(sessionProvider.notifier) as GuestProbeSession).replace(
        const SessionUser(
          id: 'existing-account-1',
          email: '',
          isLocalOnly: false,
        ),
      );
  void close() {
    container.dispose();
    dio.close(force: true);
    db.close();
  }
}
