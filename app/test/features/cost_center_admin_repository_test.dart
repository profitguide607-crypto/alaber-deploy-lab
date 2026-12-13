import 'dart:typed_data';

import 'package:app/core/session/session_providers.dart';
import 'package:app/features/reports/cost_center_admin_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class CostCenterAdapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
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
  test('admin operations target company-scoped audited endpoints with exact payloads', () async {
    final adapter = CostCenterAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/v1'))
      ..httpClientAdapter = adapter;
    final container = ProviderContainer(
      overrides: [dioProvider.overrideWithValue(dio)],
    );
    addTearDown(container.dispose);
    final repository = container.read(costCenterAdminRepositoryProvider);
    await repository.create('co-1', {
      'code': 'BR-2',
      'nameAr': 'فرع',
      'nameEn': 'Branch',
      'centerType': 'branch',
    });
    await repository.assignWarehouse('co-1', 'wh-1', 'cc-1');
    await repository.assignWarehouse('co-1', 'wh-1', null);
    await repository.grant('co-1', 'cc-1', 'user-2');
    await repository.revoke('co-1', 'cc-1', 'user-2');
    expect(adapter.requests.map((r) => '${r.method} ${r.uri.path}'), [
      'POST /v1/companies/co-1/cost-centers',
      'PATCH /v1/companies/co-1/warehouses/wh-1/cost-center',
      'PATCH /v1/companies/co-1/warehouses/wh-1/cost-center',
      'POST /v1/companies/co-1/cost-centers/cc-1/access/user-2',
      'DELETE /v1/companies/co-1/cost-centers/cc-1/access/user-2',
    ]);
    expect(adapter.requests[0].data['centerType'], 'branch');
    expect(adapter.requests[1].data['costCenterId'], 'cc-1');
    expect(adapter.requests[2].data['costCenterId'], isNull);
  });
}
