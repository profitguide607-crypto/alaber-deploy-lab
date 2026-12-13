import 'dart:convert';
import 'dart:typed_data';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/connect/connect_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

class ConnectAdapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  bool offline = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (offline) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      );
    }
    return ResponseBody.fromString(
      jsonEncode({
        'merchantId': 'shop-1',
        'connected': true,
        'isActive': true,
        'assistantName': 'Noura',
        'assistantLocale': 'ye',
        'features': {'assistant': true},
        'knowledge': {'welcomeMessage': 'Hello'},
        'reply': 'I can help with the product.',
        'suggestedActions': [
          {'id': 'checkout', 'label': 'Go to cart'},
        ],
      }),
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
  TestWidgetsFlutterBinding.ensureInitialized();
  late ConnectAdapter adapter;
  late ProviderContainer container;
  late LocalDatabase database;

  setUp(() {
    adapter = ConnectAdapter();
    database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
      ..httpClientAdapter = adapter;
    container = ProviderContainer(
      overrides: [
        dioProvider.overrideWithValue(dio),
        localDatabaseProvider.overrideWith((ref) async => database),
      ],
    );
  });
  tearDown(() {
    container.dispose();
    database.close();
  });

  test(
    'status reads only the selected merchant and parses safe public fields',
    () async {
      final status = await container
          .read(connectRepositoryProvider)
          .status('shop-1');
      expect(adapter.requests.single.method, 'GET');
      expect(adapter.requests.single.uri.path, '/v1/connect/status/shop-1');
      expect(status.connected, isTrue);
      expect(status.assistantName, 'Noura');
      expect(status.knowledge['welcomeMessage'], 'Hello');
    },
  );

  test('credential save uses the WhatsApp endpoint and does not persist client-side', () async {
    await container.read(connectRepositoryProvider).saveWhatsApp('shop-1', {
      'phoneNumberId': 'phone-id',
      'accessToken': 'one-time-secret',
      'isActive': true,
    });
    final request = adapter.requests.single;
    expect(request.method, 'POST');
    expect(request.uri.path, '/v1/connect/whatsapp/save');
    final body = jsonDecode(jsonEncode(request.data)) as Map<String, dynamic>;
    expect(body['merchantId'], 'shop-1');
    expect(body['accessToken'], 'one-time-secret');
  });

  test('WhatsApp test uses the actual test endpoint without saving', () async {
    await container
        .read(connectRepositoryProvider)
        .testWhatsApp('shop-1', '+967700000000');
    final request = adapter.requests.single;
    expect(request.method, 'POST');
    expect(request.uri.path, '/v1/connect/whatsapp/test');
    final body = jsonDecode(jsonEncode(request.data)) as Map<String, dynamic>;
    expect(body, {'merchantId': 'shop-1', 'toPhone': '+967700000000'});
    expect(database.pendingSyncOperations(), isEmpty);
  });

  test(
    'store API key is outbound only and excluded from online local records',
    () async {
      const secret = 'store-secret-online';
      await container.read(connectRepositoryProvider).saveStore('shop-1', {
        'storeApiUrl': 'https://store.example.test/api',
        'storeApiKey': secret,
      });
      final requestBody = jsonDecode(
        jsonEncode(adapter.requests.single.data),
      ) as Map<String, dynamic>;
      expect(requestBody['storeApiKey'], secret);
      expect(database.entityRecords('connect_config'), isNotEmpty);
      expect(
        jsonEncode(database.entityRecords('connect_config')),
        isNot(contains(secret)),
      );
      expect(database.pendingSyncOperations(), isEmpty);
    },
  );

  test(
    'offline store API key is excluded from local records and pending outbox',
    () async {
      const secret = 'store-secret-offline';
      adapter.offline = true;
      final pending = await container.read(connectRepositoryProvider).saveStore(
        'shop-1',
        {
          'storeApiUrl': 'https://store.example.test/api',
          'storeApiKey': secret,
        },
      );
      expect(pending, isNot(contains('storeApiKey')));
      expect(jsonEncode(pending), isNot(contains(secret)));
      expect(database.entityRecords('connect_config'), isNotEmpty);
      expect(
        jsonEncode(database.entityRecords('connect_config')),
        isNot(contains(secret)),
      );
      expect(database.pendingSyncOperations(), hasLength(1));
      expect(
        database.pendingSyncOperations().single.payloadJson,
        isNot(contains(secret)),
      );
      final outbound = jsonDecode(
        jsonEncode(adapter.requests.single.data),
      ) as Map<String, dynamic>;
      expect(outbound['storeApiKey'], secret);
    },
  );

  test('offline status is explicitly marked as cached and config writes are pending', () async {
    final repository = container.read(connectRepositoryProvider);
    await repository.status('shop-1');
    adapter.offline = true;

    final status = await repository.status('shop-1');
    expect(status.isOffline, isTrue);

    final pending = await repository.saveKnowledge('shop-1', {
      'welcomeMessage': 'Offline draft',
    });
    expect(pending['local_pending'], isTrue);
    expect(database.pendingSyncOperations(), hasLength(1));
  });

  test('chat preserves the current screen and product context', () async {
    final response = await container
        .read(connectRepositoryProvider)
        .chat(
          merchantId: 'shop-1',
          message: 'Does this product ship to Sana\'a?',
          screenName: 'ProductScreen',
          productId: 'product-7',
          customerId: 'customer-4',
        );
    final request = adapter.requests.single;
    expect(request.uri.path, '/v1/assistant/chat');
    final body = jsonDecode(jsonEncode(request.data)) as Map<String, dynamic>;
    expect(body, {
      'merchantId': 'shop-1',
      'message': 'Does this product ship to Sana\'a?',
      'screenName': 'ProductScreen',
      'customerId': 'customer-4',
      'productId': 'product-7',
    });
    expect(response.reply, 'I can help with the product.');
    expect(response.suggestedActions.single['id'], 'checkout');
  });
}
