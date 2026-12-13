// In-process HTTP doubles only: no live server or customer/business data.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:app/core/networking/auth_interceptor.dart';
import 'package:app/core/session/session_storage.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'auth_interceptor_test.dart' show MemoryStorage;

const authority = 'https://api.example.test/v1';
const old = SessionTokens(
  authority: authority,
  accessToken: 'old-access',
  refreshToken: 'old-refresh',
);
const next = SessionTokens(
  authority: authority,
  accessToken: 'other-access',
  refreshToken: 'other-refresh',
);
ResponseBody jsonBody(Map<String, dynamic> value, int code) =>
    ResponseBody.fromString(
      jsonEncode(value),
      code,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

class DelayedAdapter implements HttpClientAdapter {
  final entered = Completer<void>(), release = Completer<void>();
  bool refreshMode = true;
  int refreshes = 0;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? body,
    Future<void>? cancel,
  ) async {
    if (refreshMode && !options.path.endsWith('/auth/refresh')) {
      return jsonBody({'expired': true}, 401);
    }
    if (options.path.endsWith('/auth/refresh')) refreshes++;
    if (!entered.isCompleted) entered.complete();
    await release.future;
    return refreshMode
        ? jsonBody({
            'accessToken': 'rotated-old-access',
            'refreshToken': 'rotated-old-refresh',
          }, 201)
        : jsonBody({'private_owner': 'old'}, 200);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('atomic secure-store refresh loses to a queued logout', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final storage = SecureSessionStorage();
    await storage.write(old);
    final logout = storage.clear();
    final refresh = storage.replaceIfCurrent(old, next);
    await logout;
    expect(await refresh, isFalse);
    expect(await storage.read(), isNull);
  });
  test(
    'atomic secure-store refresh cannot replace another signed-in account',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final storage = SecureSessionStorage();
      await storage.write(old);
      final switchAccount = storage.write(next);
      final refresh = storage.replaceIfCurrent(old, old);
      await switchAccount;
      expect(await refresh, isFalse);
      expect((await storage.read())!.accessToken, next.accessToken);
    },
  );
  test(
    'logout queued after refresh still clears the final credential record',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final storage = SecureSessionStorage();
      await storage.write(old);
      final refresh = storage.replaceIfCurrent(old, next);
      final logout = storage.clear();
      expect(await refresh, isTrue);
      await logout;
      expect(await storage.read(), isNull);
    },
  );
  for (final replacement in [false, true]) {
    test(
      'late former-user refresh cannot overwrite ${replacement ? 'another customer' : 'cleared session'}',
      () async {
        final storage = MemoryStorage(old), adapter = DelayedAdapter();
        final dio = Dio(BaseOptions(baseUrl: authority))
          ..httpClientAdapter = adapter;
        final refresh = Dio(BaseOptions(baseUrl: authority))
          ..httpClientAdapter = adapter;
        addTearDown(() => dio.close(force: true));
        addTearDown(() => refresh.close(force: true));
        dio.interceptors.add(
          AuthInterceptor(
            dio: dio,
            baseUrl: authority,
            storage: storage,
            refreshDio: refresh,
          ),
        );
        final request = dio.get('/identity-probe');
        final checked = expectLater(request, throwsA(isA<DioException>()));
        await adapter.entered.future;
        if (replacement) {
          await storage.write(next);
        } else {
          await storage.clear();
        }
        adapter.release.complete();
        await checked;
        expect(
          (await storage.read())?.accessToken,
          replacement ? next.accessToken : null,
        );
        expect(adapter.refreshes, 1);
      },
    );
  }
  for (final initiallyAnonymous in [false, true]) {
    test(
      'delayed ${initiallyAnonymous ? 'anonymous' : 'former-account'} response is not delivered into new customer context',
      () async {
        final storage = MemoryStorage(initiallyAnonymous ? null : old);
        final adapter = DelayedAdapter()..refreshMode = false;
        final dio = Dio(BaseOptions(baseUrl: authority))
          ..httpClientAdapter = adapter;
        addTearDown(() => dio.close(force: true));
        dio.interceptors.add(
          AuthInterceptor(dio: dio, baseUrl: authority, storage: storage),
        );
        final request = dio.get('/identity-probe');
        final checked = expectLater(request, throwsA(isA<DioException>()));
        await adapter.entered.future;
        await storage.write(next);
        adapter.release.complete();
        await checked;
        expect((await storage.read())!.accessToken, next.accessToken);
      },
    );
  }
}
