import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/search/search_remote.dart';
import 'package:app/features/search/search_models.dart';

void main() {
  test('offline search never invokes the network interceptor', () async {
    final dio = Dio();
    addTearDown(dio.close);
    var calls = 0;
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) {
          calls++;
          h.reject(DioException(requestOptions: o));
        },
      ),
    );
    await expectLater(
      SearchRemote(dio).search(
        const SearchRequest(company: 'a', text: '778'),
        networkAllowed: false,
      ),
      throwsStateError,
    );
    expect(calls, 0);
  });
  test('explicit server search uses encoded company path typed topic filters pagination', () async {
    final dio = Dio();
    addTearDown(dio.close);
    RequestOptions? options;
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) {
          options = o;
          h.resolve(
            Response(
              requestOptions: o,
              data: {
                'items': [
                  {
                    'id': 'p1',
                    'topic': 'products',
                    'title': 'Product',
                    'values': {'sku': 'SKU-1'},
                  },
                ],
                'total': 1,
              },
            ),
          );
        },
      ),
    );
    final page = await SearchRemote(dio).search(
      SearchRequest(
        company: 'company/a',
        topic: 'products',
        text: 'sku',
        from: DateTime(2026, 11, 1),
        to: DateTime(2026, 11, 1),
        category: 'cat',
        limit: 10,
        offset: 5,
      ),
      networkAllowed: true,
    );
    expect(options!.path, '/companies/company%2Fa/search/products');
    expect(options!.queryParameters['from'], '2026-11-01');
    expect(options!.queryParameters['category'], 'cat');
    expect(options!.queryParameters['offset'], 5);
    expect(page.remote, true);
    expect(page.items.single.id, 'p1');
  });
  test('unknown topic cannot construct arbitrary endpoint', () async {
    final dio = Dio();
    addTearDown(dio.close);
    await expectLater(
      SearchRemote(dio).search(
        const SearchRequest(company: 'a', topic: '../../users'),
        networkAllowed: true,
      ),
      throwsArgumentError,
    );
  });
}
