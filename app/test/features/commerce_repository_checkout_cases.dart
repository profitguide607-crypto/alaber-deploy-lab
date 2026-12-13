part of 'commerce_repository_test.dart';

void _checkoutCases() {
  test('checkout sends optional coupon and quote currency while preserving its key', () async {
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    database.setSyncMetadata('local_session_user_id', 'test-account');
    final adapter = _PathAdapter();
    final container = _connected(database, adapter);
    await primeCartScope(container);
    await container.read(syncEngineProvider.future);
    final repository = container.read(commerceRepositoryProvider);
    final quote = _seedReviewedCart(database, 'variant-1');
    await repository.checkout(
      reviewedCloudQuote: quote,
      addressId: 'addr-1',
      companyId: 'co-1',
      warehouseId: 'wh-1',
      idempotencyKey: 'order-12345678901234567890',
      quoteCurrency: 'USD',
      couponCode: 'SAVE10',
    );
    await repository.checkout(
      reviewedCloudQuote: _seedReviewedCart(database, 'variant-2'),
      addressId: 'addr-1',
      companyId: 'co-1',
      warehouseId: 'wh-1',
      idempotencyKey: 'order-abcdefghij1234567890',
    );
    expect(adapter.requests.map((request) => request.method), ['POST', 'POST']);
    expect(adapter.requests.first.uri.path, '/v1/orders');
    expect(
      adapter.requests.first.headers['Idempotency-Key'],
      'order-12345678901234567890',
    );
    expect(
      jsonDecode(jsonEncode(adapter.requests.first.data))['quoteCurrency'],
      'USD',
    );
    expect(
      jsonDecode(jsonEncode(adapter.requests.first.data))['couponCode'],
      'SAVE10',
    );
    expect(adapter.requests.last.data.containsKey('quoteCurrency'), isFalse);
    expect(adapter.requests.last.data.containsKey('couponCode'), isFalse);
  });

  test('confirmed checkout replaces the local placeholder and clears cached cart lines', () async {
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    database.setSyncMetadata('local_session_user_id', 'test-account');
    final quote = _seedReviewedCart(database, 'variant-1');
    final adapter = _PathAdapter();
    final container = _connected(database, adapter);
    await primeCartScope(container);
    await container.read(syncEngineProvider.future);

    final result = await container
        .read(commerceRepositoryProvider)
        .checkout(
          reviewedCloudQuote: quote,
          addressId: 'addr-1',
          companyId: 'co-1',
          warehouseId: 'wh-1',
          idempotencyKey: 'order-confirmed-key',
        );

    expect(result['id'], 'order-server-1');
    expect(
      database.entityRecord(
        'order',
        commerceTestId(
          database,
          'order-server-1',
          companyId: 'co-1',
          warehouseId: 'wh-1',
        ),
      ),
      isNotNull,
    );
    expect(
      database.entityRecord(
        'order',
        commerceTestId(
          database,
          'local-order-confirmed-key',
          companyId: 'co-1',
          warehouseId: 'wh-1',
        ),
      ),
      isNull,
    );
    expect(
      database.entityRecord(
        'cart_line',
        commerceTestId(
          database,
          'variant-1',
          companyId: 'co-1',
          warehouseId: 'wh-1',
        ),
      ),
      isNull,
    );
    expect(database.pendingSyncOperations(), isEmpty);
  });

  test('checkout refuses to send a cart that changed after review', () async {
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    database.setSyncMetadata('local_session_user_id', 'test-account');
    final quote = _seedReviewedCart(database, 'variant-reviewed');
    database.upsertEntityRecord(
      entityType: 'cart_line',
      entityId: commerceTestId(
        database,
        'variant-reviewed',
        companyId: 'co-1',
        warehouseId: 'wh-1',
      ),
      version: 1,
      payload: {
        'variant_id': 'variant-reviewed',
        'company_id': 'co-1',
        'warehouse_id': 'wh-1',
        'quantity': 1,
      },
    );
    final adapter = CommerceAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
      ..httpClientAdapter = adapter;
    final container = ProviderContainer(
      overrides: [
        dioProvider.overrideWithValue(dio),
        sessionProvider.overrideWith(_CartUser.new),
        localDatabaseProvider.overrideWith((ref) async => database),
      ],
    );
    addTearDown(container.dispose);
    await primeCartScope(container);
    addTearDown(database.close);

    await expectLater(
      container
          .read(commerceRepositoryProvider)
          .checkout(
            reviewedCloudQuote: quote,
            addressId: 'addr-1',
            companyId: 'co-1',
            warehouseId: 'wh-1',
            idempotencyKey: 'order-reviewed-key',
            expectedItems: const [
              {
                'variant_id': 'variant-reviewed',
                'company_id': 'co-1',
                'warehouse_id': 'wh-1',
                'quantity': 2,
              },
            ],
          ),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'reason',
          contains('Cart changed after it was reviewed'),
        ),
      ),
    );
    expect(adapter.requests, isEmpty);
    expect(
      database.entityRecord(
        'order',
        commerceTestId(
          database,
          'local-order-reviewed-key',
          companyId: 'co-1',
          warehouseId: 'wh-1',
        ),
      ),
      isNull,
    );
  });

  test(
    'offline checkout stores a reviewed quote and preserves the cart',
    () async {
      final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      database.setSyncMetadata('local_session_user_id', 'test-account');
      database.upsertEntityRecord(
        entityType: 'cart_line',
        entityId: commerceTestId(
          database,
          'v-priced',
          companyId: 'co-1',
          warehouseId: 'wh-1',
        ),
        version: 1,
        payload: {
          'variant_id': 'v-priced',
          'company_id': 'co-1',
          'warehouse_id': 'wh-1',
          'quantity': 2,
          'unit_price_minor': 1250,
          'currency': 'JOD',
        },
      );
      final adapter = CommerceAdapter(statusCode: 500);
      final container = _connected(database, adapter, online: false);
      await primeCartScope(container);
      await container.read(syncEngineProvider.future);

      final quote = _seedReviewedCart(database, 'v-priced');
      final result = await container
          .read(commerceRepositoryProvider)
          .checkout(
            addressId: 'addr-1',
            companyId: 'co-1',
            warehouseId: 'wh-1',
            idempotencyKey: 'offline-priced-key',
            reviewedCloudQuote: quote,
          );
      final orderOperations = database
          .pendingSyncOperations()
          .where((operation) => operation.entityType == 'order')
          .toList();
      expect(orderOperations, hasLength(1));
      expect(adapter.requests, isEmpty);
      final payload = jsonDecode(
        orderOperations.single.payloadJson,
      ) as Map<String, dynamic>;
      expect(result['status'], 'awaiting_price_confirmation');
      expect(payload['sync_action'], 'checkout');
      expect(payload['_commerce_command']['request']['reviewedPrice'], {
        'subtotalMinor': 2500,
        'totalMinor': 2500,
        'currency': 'JOD',
      });
      expect(
        database.entityRecord(
          'cart_line',
          commerceTestId(
            database,
            'v-priced',
            companyId: 'co-1',
            warehouseId: 'wh-1',
          ),
        ),
        isNotNull,
      );
    },
  );

  test('coupon checkout offline without a reviewed quote does not enqueue or clear the cart', () async {
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    database.setSyncMetadata('local_session_user_id', 'test-account');
    database.upsertEntityRecord(
      entityType: 'cart_line',
      entityId: commerceTestId(
        database,
        'v-coupon',
        companyId: 'co-1',
        warehouseId: 'wh-1',
      ),
      version: 1,
      payload: {
        'variant_id': 'v-coupon',
        'company_id': 'co-1',
        'warehouse_id': 'wh-1',
        'quantity': 1,
        'unit_price_minor': 1250,
        'currency': 'JOD',
      },
    );
    final adapter = CommerceAdapter(statusCode: 500);
    final container = _connected(database, adapter, online: false);
    await primeCartScope(container);
    await container.read(syncEngineProvider.future);

    await expectLater(
      container
          .read(commerceRepositoryProvider)
          .checkout(
            addressId: 'addr-1',
            companyId: 'co-1',
            warehouseId: 'wh-1',
            idempotencyKey: 'offline-coupon-key',
            couponCode: 'SAVE10',
          ),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'reason',
          'server_delivery_quote_required',
        ),
      ),
    );
    expect(adapter.requests, isEmpty);
    expect(database.pendingSyncOperations(), isEmpty);
    expect(
      database.entityRecord(
        'cart_line',
        commerceTestId(
          database,
          'v-coupon',
          companyId: 'co-1',
          warehouseId: 'wh-1',
        ),
      ),
      isNotNull,
    );
  });
}
