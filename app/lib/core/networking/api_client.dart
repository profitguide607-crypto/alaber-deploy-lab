import 'package:dio/dio.dart';

const apiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'https://alaberph.com/v1',
);

/// Returns a safe, canonical API base URL, or null for unsupported input.
/// API endpoints must be absolute HTTP(S) URLs without credentials, queries,
/// or fragments so they cannot silently redirect requests elsewhere.
String? normalizeApiBaseUrl(String value) {
  final trimmed = value.trim();
  final uri = Uri.tryParse(trimmed);
  if (uri == null ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment) {
    return null;
  }
  final path = uri.path.replaceFirst(RegExp(r'/+$'), '');
  return uri.replace(path: path).toString();
}

String requireValidApiBaseUrl(String value) {
  final normalized = normalizeApiBaseUrl(value);
  if (normalized == null) {
    throw ArgumentError.value(value, 'baseUrl', 'Expected an absolute HTTP(S) API URL');
  }
  return normalized;
}

class ApiFailure implements Exception {
  const ApiFailure(this.statusCode, this.message);
  final int? statusCode;
  final String message;
  @override
  String toString() => message;
}

class ApiClient {
  ApiClient({Dio? dio, String baseUrl = apiBaseUrl})
    : dio = dio ?? Dio(),
      baseUrl = requireValidApiBaseUrl(baseUrl) {
    this.dio.options = BaseOptions(
      baseUrl: this.baseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
      sendTimeout: const Duration(seconds: 15),
      headers: const {'Accept': 'application/json'},
      contentType: Headers.jsonContentType,
    );
  }

  final Dio dio;
  final String baseUrl;

  Future<T> request<T>(Future<Response<T>> Function() call) async {
    try {
      final response = await call();
      return response.data as T;
    } on DioException catch (error) {
      final body = error.response?.data;
      final message = body is Map && body['message'] is String
          ? body['message'] as String
          : error.type == DioExceptionType.connectionError ||
                error.type == DioExceptionType.connectionTimeout
          ? 'Network unavailable'
          : 'Request failed';
      throw ApiFailure(error.response?.statusCode, message);
    }
  }
}
