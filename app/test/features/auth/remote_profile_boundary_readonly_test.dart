import 'dart:convert';
import 'dart:typed_data';

import 'package:app/core/session/session_storage.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

// Network vectors only: no database, account creation, filesystem or real server.
class _Storage implements SessionStorage {
  int writes = 0;
  @override
  Future<SessionTokens?> read() async => null;
  @override
  Future<void> write(SessionTokens tokens, {bool? persist}) async => writes++;
  @override
  Future<void> clear() async {}
}

class _Adapter implements HttpClientAdapter {
  _Adapter(this.body);
  final Map<String, dynamic> body;
  int calls = 0;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    return ResponseBody.fromString(
      jsonEncode(body),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Map<String, dynamic> profile() => {
  'user': <String, dynamic>{
    'id': 'remote-user-1',
    'email': '',
    'status': 'active',
  },
  'companyRoles': [
    {
      'companyId': 'company-1',
      'roles': ['customer'],
      'permissions': ['screen:catalog'],
    },
  ],
};

void main() {
  test(
    'remote account preserves issuer scopes but can never become local owner',
    () {
      final user = SessionUser.fromRemoteJson(profile());
      expect(user.id, 'remote-user-1');
      expect(user.isWorkspaceOwner, isFalse);
      expect(user.isLocalOnly, isFalse);
      expect(user.hasPermissionFor('company-1', 'screen:catalog'), isTrue);
      expect(user.hasPermissionFor('other-company', 'screen:catalog'), isFalse);
      expect(user.hasPermissionFor('company-1', 'users:manage'), isFalse);
    },
  );
  for (final key in ['is_local_admin', 'local_only', 'is_guest']) {
    for (final nested in [true, false]) {
      test('network rejects $key privilege claim nested=$nested', () {
        final value = profile();
        (nested ? value['user'] as Map : value)[key] = true;
        expect(() => SessionUser.fromRemoteJson(value), throwsFormatException);
      });
    }
  }
  for (final status in ['inactive', 'disabled', 'banned', 1, false]) {
    test('network rejects non-active status $status', () {
      final value = profile();
      (value['user'] as Map)['status'] = status;
      expect(() => SessionUser.fromRemoteJson(value), throwsFormatException);
    });
  }
  for (final id in ['', '../owner', 'remote user', null, 7]) {
    test('network rejects invalid principal $id', () {
      final value = profile();
      (value['user'] as Map)['id'] = id;
      expect(() => SessionUser.fromRemoteJson(value), throwsFormatException);
    });
  }
  for (final roles in <dynamic>[
    'owner',
    [{}],
    [
      {
        'companyId': 'company-1',
        'roles': [7],
      },
    ],
    [
      {
        'companyId': 'company-1',
        'permissions': [''],
      },
    ],
    [
      {'companyId': 'company-1'},
      {'companyId': 'company-1'},
    ],
  ]) {
    test('network rejects malformed/duplicate scope ${jsonEncode(roles)}', () {
      final value = profile()..['companyRoles'] = roles;
      expect(() => SessionUser.fromRemoteJson(value), throwsFormatException);
    });
  }
  test('local owner restoration remains a separate existing decoder', () {
    final local = SessionUser.fromJson({
      'id': 'existing-local-owner',
      'is_local_admin': true,
      'local_only': true,
    });
    expect(local.isWorkspaceOwner, isTrue);
  });
  test(
    'actual repository currentUser rejects remote local-owner injection',
    () async {
      final value = profile();
      (value['user'] as Map)['is_local_admin'] = true;
      final adapter = _Adapter(value);
      final store = _Storage();
      final dio = Dio(BaseOptions(baseUrl: 'https://test.invalid/v1'))
        ..httpClientAdapter = adapter;
      await expectLater(
        AuthRepository(dio, store).currentUser(),
        throwsFormatException,
      );
      expect(store.writes, 0);
      expect(adapter.calls, 1);
      dio.close();
    },
  );
  for (final token in ['', 'contains space', 'has\nnewline', null, 17]) {
    test(
      'registration rejects malformed token $token before persistence',
      () async {
        final store = _Storage();
        final adapter = _Adapter({
          'accessToken': token,
          'refreshToken': 'public-vector',
        });
        final dio = Dio(BaseOptions(baseUrl: 'https://test.invalid/v1'))
          ..httpClientAdapter = adapter;
        await expectLater(
          AuthRepository(dio, store).register(
            displayName: 'Public vector',
            phone: '+967777123456',
            password: 'public-test-vector-only',
          ),
          throwsFormatException,
        );
        expect(store.writes, 0);
        expect(adapter.calls, 1);
        dio.close();
      },
    );
  }
}
