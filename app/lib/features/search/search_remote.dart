import 'package:dio/dio.dart';

import 'search_models.dart';
import 'search_registry.dart';

/// Explicit server-only lookup. Never invoked by autocomplete and never writes
/// remote suggestions to the local DB or pretends they are synchronization.
class SearchRemote {
  const SearchRemote(this.dio);
  final Dio dio;
  Future<SearchPage> search(
    SearchRequest request, {
    required bool networkAllowed,
    CancelToken? cancelToken,
  }) async {
    if (!networkAllowed) throw StateError('search_offline');
    request.validate();
    if (request.topic != null) searchSpec(request.topic!);
    final response = await dio.get<Map<String, dynamic>>(
      '/companies/${Uri.encodeComponent(request.company)}/search${request.topic == null ? '' : '/${request.topic}'}',
      queryParameters: {
        'q': request.text,
        'limit': request.limit,
        'offset': request.offset,
        if (request.from != null)
          'from': searchDay(request.from!).toIso8601String().substring(0, 10),
        if (request.to != null)
          'to': searchDay(request.to!).toIso8601String().substring(0, 10),
        if (request.category != null) 'category': request.category,
      },
      cancelToken: cancelToken,
    );
    final body = response.data ?? {};
    return SearchPage(
      (body['items'] as List? ?? [])
          .map(
            (row) => SearchHit.fromJson(Map<String, dynamic>.from(row as Map)),
          )
          .toList(),
      (body['total'] as num?)?.toInt() ?? 0,
      remote: true,
    );
  }
}
