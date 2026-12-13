import 'dart:typed_data';

import 'package:app/core/local_offline/local_offline_config.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _OnlineSettings extends NetworkSettingsController {
  @override
  NetworkSettings build() => const NetworkSettings.defaults().copyWith(
    mode: NetworkMode.onlineOnly,
    syncEnabled: true,
  );
}

class _CountingAdapter implements HttpClientAdapter {
  int requests = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests++;
    return ResponseBody.fromString('{}', 200);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('local review build blocks network despite online settings and auth bypass', () async {
    if (!localOfflineReview) {
      expect(localOfflineReview, isFalse);
      return;
    }
    final container = ProviderContainer(
      overrides: [networkSettingsProvider.overrideWith(_OnlineSettings.new)],
    );
    addTearDown(container.dispose);
    final adapter = _CountingAdapter();
    final dio = container.read(dioProvider)..httpClientAdapter = adapter;

    await expectLater(dio.get<void>('/probe'), throwsA(isA<DioException>()));
    await expectLater(
      dio.post<void>(
        '/auth/login',
        options: Options(extra: const {'allowExplicitOnlineAuth': true}),
      ),
      throwsA(isA<DioException>()),
    );

    expect(adapter.requests, 0);
  });
}
