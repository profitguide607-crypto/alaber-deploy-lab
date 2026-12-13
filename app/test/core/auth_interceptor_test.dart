import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:app/core/networking/auth_interceptor.dart';
import 'package:app/core/session/session_storage.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class MemoryStorage implements SessionStorage {
  MemoryStorage(this.tokens);
  SessionTokens? tokens;
  bool? persisted;
  @override
  Future<void> clear() async => tokens = null;
  @override
  Future<SessionTokens?> read() async => tokens;
  @override
  Future<void> write(SessionTokens value, {bool? persist}) async {
    tokens = value;
    persisted = persist ?? persisted;
  }
}

class AuthAdapter implements HttpClientAdapter {
  AuthAdapter({this.refreshStatus = 201});
  final int refreshStatus;
  int refreshes = 0;
  int authorizedCalls = 0;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.path.endsWith('/auth/refresh')) {
      refreshes++;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      return ResponseBody.fromString(
        jsonEncode({
          'accessToken': 'fresh-access',
          'refreshToken': 'fresh-refresh',
        }),
        refreshStatus,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    if (options.headers['Authorization'] == 'Bearer fresh-access') {
      authorizedCalls++;
      return ResponseBody.fromString(
        jsonEncode({'ok': true}),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    return ResponseBody.fromString(
      jsonEncode({'message': 'expired'}),
      401,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('parallel unauthorized requests share one refresh rotation and replay with new access token', () async {
    final adapter = AuthAdapter();
    final storage = MemoryStorage(
      const SessionTokens(
        authority: 'https://api.example.test/v1',
        accessToken: 'expired-access',
        refreshToken: 'old-refresh',
      ),
    );
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
      ..httpClientAdapter = adapter;
    final refreshDio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
      ..httpClientAdapter = adapter;
    dio.interceptors.add(
      AuthInterceptor(
        dio: dio,
        baseUrl: 'https://api.example.test/v1',
        storage: storage,
        refreshDio: refreshDio,
      ),
    );
    final results = await Future.wait([
      dio.get('/catalog/products'),
      dio.get('/catalog/companies'),
    ]);
    expect(results, hasLength(2));
    expect(adapter.refreshes, 1);
    expect(adapter.authorizedCalls, 2);
    expect(storage.tokens?.refreshToken, 'fresh-refresh');
  });

  test('authenticated auth endpoints retain the bearer token', () async {
    final adapter = AuthAdapter();
    final storage = MemoryStorage(
      const SessionTokens(
        accessToken: 'fresh-access',
        refreshToken: 'refresh',
        authority: 'https://api.example.test/v1',
      ),
    );
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
      ..httpClientAdapter = adapter;
    dio.interceptors.add(
      AuthInterceptor(
        dio: dio,
        baseUrl: 'https://api.example.test/v1',
        storage: storage,
      ),
    );

    final response = await dio.get<Map<String, dynamic>>('/auth/me');
    expect(response.data?['ok'], isTrue);
    expect(adapter.authorizedCalls, 1);
  });

  test(
    'expired refresh clears tokens and notifies the session exactly once',
    () async {
      final adapter = AuthAdapter(refreshStatus: 401);
      final storage = MemoryStorage(
        const SessionTokens(
          accessToken: 'stale',
          refreshToken: 'expired',
          authority: 'https://api.example.test/v1',
        ),
      );
      final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
        ..httpClientAdapter = adapter;
      final refreshDio = Dio(
        BaseOptions(baseUrl: 'https://api.example.test/v1'),
      )..httpClientAdapter = adapter;
      var expired = 0;
      dio.interceptors.add(
        AuthInterceptor(
          dio: dio,
          baseUrl: 'https://api.example.test/v1',
          storage: storage,
          refreshDio: refreshDio,
          onSessionExpired: () => expired++,
        ),
      );

      await expectLater(
        dio.get('/catalog/products'),
        throwsA(isA<DioException>()),
      );
      expect(storage.tokens, isNull);
      expect(expired, 1);
    },
  );
}
