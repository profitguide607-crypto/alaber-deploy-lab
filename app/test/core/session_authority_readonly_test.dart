import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:app/core/networking/auth_interceptor.dart';
import 'package:app/core/networking/session_authority.dart';
import 'package:app/core/session/session_storage.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'auth_interceptor_test.dart' show MemoryStorage;

const issuer = 'https://issuer.invalid/v1';
const other = 'https://other.invalid/v1';
const tokens = SessionTokens(
  accessToken: 'private-access',
  refreshToken: 'private-refresh',
  authority: issuer,
);

// Fake HTTP adapter only. No network, DB, commercial request or transaction.
class _ProbeAdapter implements HttpClientAdapter {
  final seen = <RequestOptions>[];
  Completer<void>? started;
  Completer<ResponseBody>? response;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    seen.add(options);
    started?.complete();
    return response?.future ??
        ResponseBody.fromString(
          '{"ok":true}',
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
  }

  @override
  void close({bool force = false}) {}
}

Dio _client(
  _ProbeAdapter adapter,
  SessionStorage storage, {
  String base = issuer,
  String Function()? resolve,
}) {
  final dio = Dio(BaseOptions(baseUrl: base))..httpClientAdapter = adapter;
  dio.interceptors.add(
    AuthInterceptor(
      dio: dio,
      baseUrl: base,
      storage: storage,
      baseUrlResolver: resolve,
    ),
  );
  return dio;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('exact scheme, host, port and API-path boundary, never arbitrary absolute URL', () {
    for (final target in [
      '$other/catalog',
      'https://issuer.invalid:8443/v1/catalog',
      'https://issuer.invalid/admin',
      'https://issuer.invalid/v10/catalog',
      'https://issuer.invalid/v1/../admin',
    ]) {
      expect(
        requestMatchesAuthority(
          RequestOptions(baseUrl: issuer, path: target),
          issuer,
        ),
        isFalse,
      );
    }
    expect(
      requestMatchesAuthority(
        RequestOptions(baseUrl: issuer, path: '/catalog?limit=1'),
        issuer,
      ),
      isTrue,
    );
    expect(
      requestMatchesAuthority(
        RequestOptions(baseUrl: 'http://10.0.0.1:3000/v1', path: '/auth/login'),
        'http://10.0.0.1:3000/v1',
      ),
      isFalse,
    );
    expect(
      requestMatchesAuthority(
        RequestOptions(
          baseUrl: 'http://127.0.0.1:3000/v1',
          path: '/auth/login',
        ),
        'http://127.0.0.1:3000/v1',
      ),
      isTrue,
    );
  });

  test(
    'unbound legacy online tokens are retained but never transmitted',
    () async {
      final stored = MemoryStorage(
        const SessionTokens(
          accessToken: 'legacy-access',
          refreshToken: 'legacy-refresh',
        ),
      );
      final adapter = _ProbeAdapter();
      await expectLater(
        _client(adapter, stored).get('/auth/me'),
        throwsA(isA<DioException>()),
      );
      expect(adapter.seen, isEmpty);
      expect(stored.tokens?.accessToken, 'legacy-access');
    },
  );

  test(
    'another issuer cannot receive access token or trigger refresh',
    () async {
      final stored = MemoryStorage(tokens);
      final adapter = _ProbeAdapter();
      await expectLater(
        _client(adapter, stored, base: other).get('/catalog'),
        throwsA(isA<DioException>()),
      );
      expect(adapter.seen, isEmpty);
      expect(stored.tokens, same(tokens));
    },
  );

  test('absolute URL override cannot bypass base URL authority', () async {
    final adapter = _ProbeAdapter();
    await expectLater(
      _client(adapter, MemoryStorage(tokens)).get('$other/catalog'),
      throwsA(isA<DioException>()),
    );
    expect(adapter.seen, isEmpty);
  });

  test(
    'matching authority attaches one bearer and disables redirects',
    () async {
      final adapter = _ProbeAdapter();
      await _client(adapter, MemoryStorage(tokens)).get('/auth/me');
      expect(
        adapter.seen.single.headers['Authorization'],
        'Bearer private-access',
      );
      expect(adapter.seen.single.followRedirects, isFalse);
    },
  );

  test('login never forwards a former bearer or follows redirects', () async {
    final adapter = _ProbeAdapter();
    await _client(adapter, MemoryStorage(tokens)).post(
      '/auth/login',
      data: {'identifier': 'identity-probe'},
      options: Options(headers: {'Authorization': 'must-remove'}),
    );
    expect(adapter.seen.single.headers.containsKey('Authorization'), isFalse);
    expect(adapter.seen.single.followRedirects, isFalse);
  });

  test(
    'delayed response from former authority is rejected without erasing tokens',
    () async {
      var authority = issuer;
      final stored = MemoryStorage(tokens);
      final adapter = _ProbeAdapter()
        ..started = Completer<void>()
        ..response = Completer<ResponseBody>();
      final dio = _client(adapter, stored, resolve: () => authority);
      final waiting = expectLater(
        dio.get('/catalog'),
        throwsA(isA<DioException>()),
      );
      await adapter.started!.future;
      authority = other;
      adapter.response!.complete(
        ResponseBody.fromString(
          '{}',
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        ),
      );
      await waiting;
      expect(stored.tokens, same(tokens));
      expect(adapter.seen.length, 1);
    },
  );

  test(
    'logout body with former refresh token cannot cross authority',
    () async {
      final adapter = _ProbeAdapter();
      final stored = MemoryStorage(tokens);
      await AuthRepository(
        _client(adapter, stored, base: other),
        stored,
      ).signOut();
      expect(adapter.seen, isEmpty);
      expect(stored.tokens, isNull);
    },
  );

  test(
    'secure storage writes issuer and token pair as one versioned record',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final stored = SecureSessionStorage();
      await stored.write(tokens);
      final restored = await stored.read();
      expect(restored?.authority, issuer);
      expect(restored?.accessToken, tokens.accessToken);
      expect(restored?.refreshToken, tokens.refreshToken);
      final values = await const FlutterSecureStorage().readAll();
      expect(values.containsKey('alaber.session.v2'), isTrue);
      expect(values.containsKey('alaber.access_token'), isFalse);
      expect(jsonDecode(values['alaber.session.v2']!)['schema'], 2);
      await stored.clear();
      expect(await stored.read(), isNull);
    },
  );

  test('legacy storage is not guessed, silently rebound or erased', () async {
    FlutterSecureStorage.setMockInitialValues({
      'alaber.access_token': 'old-access',
      'alaber.refresh_token': 'old-refresh',
    });
    final stored = SecureSessionStorage();
    final legacy = await stored.read();
    expect(legacy?.authority, isNull);
    expect(sessionMatchesAuthority(legacy!, issuer), isFalse);
    expect(
      (await const FlutterSecureStorage().readAll())['alaber.access_token'],
      'old-access',
    );
  });

  test(
    'ephemeral session retains issuer but persists no online credentials',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final stored = SecureSessionStorage();
      await stored.write(tokens, persist: false);
      expect((await stored.read())?.authority, issuer);
      expect(await const FlutterSecureStorage().readAll(), isEmpty);
    },
  );
}
