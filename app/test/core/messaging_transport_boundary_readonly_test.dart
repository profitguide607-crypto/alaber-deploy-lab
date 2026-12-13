import 'dart:async';
import 'dart:typed_data';

import 'package:app/modules/messaging/infrastructure/messaging_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

// No server, business records, tokens, sockets, or persistent databases.
class _Adapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  final gate = Completer<void>();
  bool wait = false;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (wait) await gate.future;
    return options.responseType == ResponseType.bytes
        ? ResponseBody.fromBytes([1, 2, 3], 200)
        : ResponseBody.fromString(
            '{}',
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
  test('Dio rejects a missing host before any transport exists', () {
    expect(
      () => Dio(BaseOptions(baseUrl: 'https:///missing-host')),
      throwsArgumentError,
    );
  });
  for (final operation in ['metadata', 'download', 'upload']) {
    Future<dynamic> invoke(RemoteMessaging port) => switch (operation) {
      'download' => port.engineBytes('attachment/probe'),
      'upload' => port.engineUpload(
        'attachment/probe',
        Uint8List.fromList([7]),
      ),
      _ => port.request('/probe'),
    };
    for (final base in [
      'http://public.invalid/v1',
      'http://localhost.attacker.invalid/v1',
      'ftp://localhost/v1',
      'https://embedded:credential@public.invalid/v1',
    ]) {
      test(
        '$operation blocks unsafe base $base before adapter dispatch',
        () async {
          final adapter = _Adapter();
          final dio = Dio(BaseOptions(baseUrl: base))
            ..httpClientAdapter = adapter;
          addTearDown(() => dio.close(force: true));
          final port = RemoteMessaging(
            dio,
            'actor',
            'company',
            () => true,
            false,
          );
          await expectLater(invoke(port), throwsStateError);
          expect(
            adapter.requests,
            isEmpty,
            reason: 'Unsafe metadata or attachment must never reach transport',
          );
        },
      );
    }
    for (final base in [
      'https://public.invalid/v1',
      'http://localhost:8080/v1',
      'http://127.0.0.1:8080/v1',
      'http://[::1]:8080/v1',
    ]) {
      test('$operation allows HTTPS or explicit HTTP loopback $base', () async {
        final adapter = _Adapter();
        final dio = Dio(BaseOptions(baseUrl: base))
          ..httpClientAdapter = adapter;
        addTearDown(() => dio.close(force: true));
        final port = RemoteMessaging(
          dio,
          'actor',
          'company',
          () => true,
          false,
        );
        final result = await invoke(port);
        expect(adapter.requests, hasLength(1));
        final request = adapter.requests.single;
        expect(request.followRedirects, isFalse);
        expect(request.uri.host, Uri.parse(base).host);
        expect(request.path, startsWith('/companies/company/messages/'));
        if (operation == 'download') {
          expect(result, orderedEquals([1, 2, 3]));
          expect(request.responseType, ResponseType.bytes);
        } else if (operation == 'upload') {
          expect(request.method, 'PUT');
          expect(request.contentType, 'application/octet-stream');
          expect(request.headers['Content-Length'], '1');
        }
      });
    }
    test('$operation rejects stale session before dispatch', () async {
      final adapter = _Adapter();
      final dio = Dio(BaseOptions(baseUrl: 'https://public.invalid/v1'))
        ..httpClientAdapter = adapter;
      addTearDown(() => dio.close(force: true));
      final port = RemoteMessaging(dio, 'actor', 'company', () => false, false);
      await expectLater(invoke(port), throwsStateError);
      expect(adapter.requests, isEmpty);
    });
    for (final changed in [
      'https://other.invalid/v1',
      'https://public.invalid/another-authority',
    ]) {
      test('$operation rejects changed bound endpoint $changed', () async {
        final adapter = _Adapter();
        final dio = Dio(BaseOptions(baseUrl: 'https://public.invalid/v1'))
          ..httpClientAdapter = adapter;
        addTearDown(() => dio.close(force: true));
        final port = RemoteMessaging(dio, 'actor', 'company', () => true, true);
        dio.options.baseUrl = changed;
        expect(port.valid, isFalse);
        expect(port.canManage, isFalse);
        await expectLater(invoke(port), throwsStateError);
        expect(adapter.requests, isEmpty);
      });
    }
    for (final change in ['session', 'endpoint']) {
      test(
        '$operation discards in-flight completion after $change changes',
        () async {
          final adapter = _Adapter()..wait = true;
          final dio = Dio(BaseOptions(baseUrl: 'https://public.invalid/v1'))
            ..httpClientAdapter = adapter;
          addTearDown(() => dio.close(force: true));
          var current = true;
          final port = RemoteMessaging(
            dio,
            'actor',
            'company',
            () => current,
            false,
          );
          final pending = invoke(port);
          final rejected = expectLater(pending, throwsStateError);
          for (var i = 0; i < 100 && adapter.requests.isEmpty; i++) {
            await Future<void>.delayed(Duration.zero);
          }
          expect(adapter.requests, hasLength(1));
          if (change == 'session') {
            current = false;
          } else {
            dio.options.baseUrl = 'https://other.invalid/v1';
          }
          adapter.gate.complete();
          await rejected;
        },
      );
    }
  }
}
