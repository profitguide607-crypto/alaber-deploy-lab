import 'dart:convert';
import 'dart:typed_data';

import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:dio/dio.dart';

class CatalogAdapter implements HttpClientAdapter {
  RequestOptions? lastRequest;
  int requests = 0;
  bool offline = false;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests++;
    lastRequest = options;
    if (offline) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      );
    }
    final body = options.uri.path.endsWith('/catalog/brands')
        ? [
            {'slug': 'novaclear', 'name': 'NovaClear'},
          ]
        : options.uri.path.contains('/catalog/products/')
        ? {
            'id': 'p-1',
            'slug': 'serum',
            'name_ar': 'سيروم',
            'name_en': 'Serum',
            'description_ar': 'وصف',
            'images': [],
            'variants': [
              {
                'id': 'v-1',
                'sku': 'S-1',
                'name': 'One',
                'price_minor': 18500,
                'currency': 'JOD',
                'in_stock': 1,
              },
            ],
          }
        : {
            'items': [
              {
                'id': 'p-1',
                'slug': 'serum',
                'name_ar': 'سيروم',
                'name_en': 'Serum',
                'category_name': 'عناية',
                'brand_name': 'NovaClear',
                'price_minor': 18500,
                'currency': 'JOD',
                'in_stock': 1,
              },
            ],
            'limit': 30,
            'offset': 30,
          };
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

class NoSessionController extends SessionController {
  @override
  Future<SessionUser?> build() async => null;
}

class LocalSessionController extends SessionController {
  @override
  Future<SessionUser?> build() async => const SessionUser(
    id: 'local-admin',
    email: 'admin',
    isLocalAdmin: true,
    isLocalOnly: true,
  );
}

class CatalogOnlineNetworkSettingsController extends NetworkSettingsController {
  @override
  NetworkSettings build() => const NetworkSettings.defaults().copyWith(
    mode: NetworkMode.hybrid,
    syncEnabled: true,
  );
}

class CatalogOfflineNetworkSettingsController extends NetworkSettingsController {
  @override
  NetworkSettings build() => const NetworkSettings.defaults();
}
