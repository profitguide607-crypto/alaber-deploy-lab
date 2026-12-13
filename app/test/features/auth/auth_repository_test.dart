import 'dart:convert';
import 'dart:typed_data';

import 'package:app/core/session/session_storage.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemoryStorage implements SessionStorage {
  _MemoryStorage({this.retainWrites = true});
  final bool retainWrites;
  SessionTokens? tokens;
  bool? persisted;

  @override
  Future<void> clear() async {
    tokens = null;
  }

  @override
  Future<SessionTokens?> read() async => tokens;

  @override
  Future<void> write(SessionTokens value, {bool? persist}) async {
    persisted = persist;
    if (retainWrites) tokens = value;
  }
}

class _PasswordChangeAdapter implements HttpClientAdapter {
  int calls = 0;
  Map<String, dynamic>? body;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    expect(options.method, 'POST');
    expect(options.path, '/auth/change-password');
    body = (options.data as Map).cast<String, dynamic>();
    return ResponseBody.fromString(
      jsonEncode({'status': 'changed'}),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _PhoneRegisterAdapter implements HttpClientAdapter {
  Map<String, dynamic>? body;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final Object response;
    if (options.path == '/auth/register') {
      body = (options.data as Map).cast<String, dynamic>();
      response = {
        'accessToken': 'public-access',
        'refreshToken': 'public-refresh',
      };
    } else {
      expect(options.path, '/auth/me');
      response = {
        'user': {
          'id': 'existing-phone-user',
          'email': '',
          'phone': '+962791234567',
          'login_phone': '+962791234567',
          'login_identifier': 'account-existing@login.alaber.invalid',
        },
        'companyRoles': <Object>[],
      };
    }
    return ResponseBody.fromString(
      jsonEncode(response),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test(
    'phone registration omits email and preserves server identity aliases',
    () async {
      final adapter = _PhoneRegisterAdapter();
      final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
        ..httpClientAdapter = adapter;
      final storage = _MemoryStorage();
      final user = await AuthRepository(dio, storage).register(
        displayName: 'Phone profile',
        phone: '+962791234567',
        password: 'public-only-registration-password',
      );
      expect(adapter.body!.containsKey('email'), isFalse);
      expect(adapter.body!['phone'], '+962791234567');
      expect(adapter.body!['allowDuplicateContact'], isFalse);
      expect(user.id, 'existing-phone-user');
      expect(user.loginPhone, '+962791234567');
      expect(user.companyRoles, isEmpty);
      expect(user.isWorkspaceOwner, isFalse);
      expect(storage.tokens?.authority, 'https://api.example.test/v1');
      expect(storage.tokens?.accessToken, 'public-access');
      expect(storage.tokens?.refreshToken, 'public-refresh');
      expect(storage.persisted, isTrue);
    },
  );

  test(
    'registration never returns a session when storage drops the write',
    () async {
      final storage = _MemoryStorage(retainWrites: false);
      final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
        ..httpClientAdapter = _PhoneRegisterAdapter();
      await expectLater(
        AuthRepository(dio, storage).register(
          displayName: 'Phone profile',
          phone: '+962791234567',
          password: 'public-only-registration-password',
        ),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'reason',
            'registration_context_changed',
          ),
        ),
      );
      expect(await storage.read(), isNull);
    },
  );

  test('cloud password changes are sent to the auth API', () async {
    final adapter = _PasswordChangeAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
      ..httpClientAdapter = adapter;
    final repository = AuthRepository(dio, _MemoryStorage());

    await repository.changePassword(
      currentPassword: 'old-password-123',
      newPassword: 'new-password-456',
    );

    expect(adapter.calls, 1);
    expect(adapter.body, {
      'currentPassword': 'old-password-123',
      'newPassword': 'new-password-456',
    });
  });
}
