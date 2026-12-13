part of 'commerce_repository_test.dart';

String commerceTestScope(
  LocalDatabase database, {
  String companyId = '',
  String warehouseId = '',
}) =>
    'account=${database.syncMetadata('local_session_user_id') ?? 'device:${database.deviceId()}'};company=$companyId;warehouse=$warehouseId';

String commerceTestId(
  LocalDatabase database,
  String id, {
  String companyId = '',
  String warehouseId = '',
}) => LocalEntityStore.scopedId(
  commerceTestScope(database, companyId: companyId, warehouseId: warehouseId),
  id,
);

class _CartUser extends SessionController {
  _CartUser([this.account = 'test-account']);
  final String account;

  @override
  Future<SessionUser?> build() async => SessionUser(
    id: account,
    email: account,
    companyRoles: const {
      'co-1': CompanyRoleScope(permissions: ['orders:read', 'orders:write']),
      'co-2': CompanyRoleScope(permissions: ['orders:read', 'orders:write']),
    },
  );

  void switchTo(String account) => state = AsyncData(
    SessionUser(
      id: account,
      email: account,
      companyRoles: state.asData!.value!.companyRoles,
    ),
  );
}

Future<void> primeCartScope(ProviderContainer container) async {
  await container.read(sessionProvider.future);
  container.read(selectedCompanyProvider.notifier).select('co-1');
  container.read(selectedWarehouseProvider.notifier).select('wh-1');
}

class _FixedNetwork extends NetworkSettingsController {
  @override
  NetworkSettings build() => const NetworkSettings.defaults();
}

final _revision = 'ab' * 32;
final _quoteHash = 'de' * 32;

Map<String, dynamic> _seedReviewedCart(LocalDatabase db, String variant) {
  final row = {
    'variant_id': variant,
    'company_id': 'co-1',
    'warehouse_id': 'wh-1',
    'quantity': 2,
    'unit_price_minor': 1250,
    'currency': 'JOD',
  };
  db.upsertEntityRecord(
    entityType: 'cart_line',
    entityId: commerceTestId(
      db,
      variant,
      companyId: 'co-1',
      warehouseId: 'wh-1',
    ),
    version: 1,
    payload: row,
  );
  db.setSyncMetadata('cart_revision_v1:test-account', _revision);
  return {
    'actorId': 'test-account',
    'companyId': 'co-1',
    'warehouseId': 'wh-1',
    'cartRevision': _revision,
    'currency': 'JOD',
    'subtotalMinor': 2500,
    'netMinor': 2500,
    'taxMinor': 0,
    'totalMinor': 2500,
    'items': [row],
    'delivery': {'id': 'standard', 'revision': 1, 'feeMinor': 0},
    'quoteHash': _quoteHash,
  };
}

ProviderContainer _connected(
  LocalDatabase db,
  HttpClientAdapter adapter, {
  bool online = true,
}) {
  final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
    ..httpClientAdapter = adapter;
  final container = ProviderContainer(
    overrides: [
      dioProvider.overrideWithValue(dio),
      sessionProvider.overrideWith(_CartUser.new),
      localDatabaseProvider.overrideWith((ref) async => db),
      networkSettingsProvider.overrideWith(_FixedNetwork.new),
      syncRuntimeProvider.overrideWith((ref) {
        final runtime = SyncRuntime(
          ref.watch(syncEngineProvider),
          signedIn: true,
          networkAllowed: online,
          wifiOnly: false,
        );
        ref.onDispose(runtime.dispose);
        return runtime; // Explicit dispatch only; no polling timers in these tests.
      }),
    ],
  );
  addTearDown(db.close);
  addTearDown(container.dispose);
  return container;
}

class CommerceAdapter implements HttpClientAdapter {
  CommerceAdapter({
    this.response = '{}',
    this.statusCode = 200,
    this.responseHeaders = const {},
  });
  final String response;
  final int statusCode;
  final Map<String, List<String>> responseHeaders;
  final requests = <RequestOptions>[];
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
      response,
      statusCode,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
        ...responseHeaders,
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _PathAdapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancel,
  ) async {
    requests.add(options);
    final row = {
      'variant_id': 'variant-7',
      'product_name': 'Serum',
      'variant_name': '30 ml',
      'quantity': 2,
      'unit_price_minor': 1250,
      'currency': 'JOD',
      'available': 8,
      'company_id': 'co-1',
      'warehouse_id': 'wh-1',
    };
    final Object body = switch ((options.method, options.uri.path)) {
      ('GET', '/v1/cart') => [],
      ('PUT', '/v1/cart/items') => {
        'owner_user_id': 'test-account',
        'company_id': 'co-1',
        'warehouse_id': 'wh-1',
        'revision': 'cd' * 32,
        'rows': [row],
      },
      ('POST', '/v1/orders') => {
        'id': 'order-server-${requests.length}',
        'company_id': 'co-1',
        'warehouse_id': 'wh-1',
        'total_minor': 2500,
        'currency': 'JOD',
        'sales_invoice_id': 'invoice-1',
        'invoice_number': 'INV-1',
        'delivery': {
          'method_id': 'standard',
          'method_revision': 1,
          'quote_hash': _quoteHash,
          'fee_minor': 0,
        },
      },
      _ => throw StateError(
        'Unexpected request: ${options.method} ${options.uri.path}',
      ),
    };
    return ResponseBody.fromString(
      jsonEncode(body),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
        'x-cart-revision': [_revision],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
