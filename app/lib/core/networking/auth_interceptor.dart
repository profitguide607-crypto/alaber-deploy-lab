import 'package:dio/dio.dart';

import '../session/session_storage.dart';
import 'maintenance_network_gate.dart';
import 'session_authority.dart';
import 'api_client.dart';

class _SessionSuperseded implements Exception {}

class AuthInterceptor extends Interceptor {
  AuthInterceptor({
    required this._dio,
    required String baseUrl,
    required this._storage,
    this.baseUrlResolver,
    this.onSessionExpired,
    this.networkGate,
    Dio? refreshDio,
  }) : _baseUrl = baseUrl,
       _refreshDio =
           refreshDio ??
           Dio(
             BaseOptions(
               baseUrl: baseUrl,
               connectTimeout: const Duration(seconds: 10),
               receiveTimeout: const Duration(seconds: 15),
             ),
           ) {
    if (networkGate != null) {
      _refreshDio.interceptors.add(networkGate!.interceptor(refreshOnly: true));
    }
  }
  final Dio _dio;
  final String _baseUrl;
  final String Function()? baseUrlResolver;
  final SessionStorage _storage;
  final Dio _refreshDio;
  final void Function()? onSessionExpired;
  final MaintenanceNetworkGate? networkGate;
  Future<SessionTokens?>? _refreshing;
  bool _expiredNotified = false;

  bool _valid(Object? context) => networkGate?.accepts(context) ?? true;
  bool _validRefresh(Object? context) =>
      _valid(context) && (networkGate?.allowsRefresh ?? true);

  Future<void> _track(Future<void> Function() action) =>
      networkGate?.trackAuth(action) ?? action();

  @override
  void onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final context = networkGate?.context;
    await _track(() async {
      try {
        if (!_valid(context)) {
          return handler.reject(networkGate!.cancelled(options));
        }
        final authority = baseUrlResolver?.call() ?? _baseUrl;
        final secretAuthority = options.extra['credentialAuthority'];
        if (!requestMatchesAuthority(options, authority) ||
            (secretAuthority != null &&
                secretAuthority != normalizeApiBaseUrl(authority))) {
          return handler.reject(_authorityRejected(options));
        }
        final replayBearer = options.headers['Authorization'];
        options.followRedirects = false;
        options.headers = Map<String, dynamic>.fromEntries(
          options.headers.entries.where(
            (entry) => entry.key.toLowerCase() != 'authorization',
          ),
        );
        final tokens = await _storage.read();
        if (options.extra['retried'] == true &&
            (tokens == null ||
                replayBearer != 'Bearer ${tokens.accessToken}')) {
          return handler.reject(_authorityRejected(options));
        }
        if (!_valid(context)) {
          return handler.reject(networkGate!.cancelled(options));
        }
        if (!requestMatchesAuthority(
          options,
          baseUrlResolver?.call() ?? _baseUrl,
        )) {
          return handler.reject(_authorityRejected(options));
        }
        if (tokens != null) {
          _expiredNotified = false;
          if (!_isPublicAuthRoute(options.path) &&
              !_isGuestSessionRoute(options)) {
            if (!sessionMatchesAuthority(tokens, authority)) {
              return handler.reject(_authorityRejected(options));
            }
            options.headers['Authorization'] = 'Bearer ${tokens.accessToken}';
          }
        }
        handler.next(options);
      } catch (_) {
        handler.reject(
          DioException(
            requestOptions: options,
            type: DioExceptionType.cancel,
            error: 'Session context is unavailable',
          ),
        );
      }
    });
  }

  DioException _authorityRejected(RequestOptions options) => DioException(
    requestOptions: options,
    type: DioExceptionType.cancel,
    error: 'session_authority_reauthentication_required',
  );

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) async {
    if (!requestMatchesAuthority(
      response.requestOptions,
      baseUrlResolver?.call() ?? _baseUrl,
    )) {
      return handler.reject(_authorityRejected(response.requestOptions));
    }
    final request = response.requestOptions;
    if (!_isPublicAuthRoute(request.path) && !_isGuestSessionRoute(request)) {
      try {
        final current = await _storage.read();
        final sent = request.headers['Authorization'];
        final expected = current == null
            ? null
            : 'Bearer ${current.accessToken}';
        if (sent != expected) {
          return handler.reject(_authorityRejected(request));
        }
      } catch (_) {
        return handler.reject(_authorityRejected(request));
      }
    }
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    final context = networkGate?.context;
    await _track(() => _handleError(err, handler, context));
  }

  Future<void> _handleError(
    DioException err,
    ErrorInterceptorHandler handler,
    Object? context,
  ) async {
    final request = err.requestOptions;
    final authority = baseUrlResolver?.call() ?? _baseUrl;
    if (!requestMatchesAuthority(request, authority)) {
      return handler.next(_authorityRejected(request));
    }
    if (!_valid(context)) return handler.next(networkGate!.cancelled(request));
    if (err.response?.statusCode != 401 ||
        _isPublicAuthRoute(request.path) ||
        _isGuestSessionRoute(request) ||
        request.extra['retried'] == true) {
      return handler.next(err);
    }
    if (!_validRefresh(context)) {
      return handler.next(networkGate!.cancelled(request));
    }
    SessionTokens? attemptedTokens;
    try {
      final tokens = await _storage.read();
      attemptedTokens = tokens;
      if (!_validRefresh(context)) {
        return handler.next(networkGate!.cancelled(request));
      }
      if (tokens == null ||
          !sessionMatchesAuthority(tokens, authority) ||
          request.headers['Authorization'] != 'Bearer ${tokens.accessToken}') {
        return handler.next(err);
      }
      final refreshing = _refreshing ??= _refresh(tokens, context, authority);
      final updated = await refreshing;
      if (identical(_refreshing, refreshing)) _refreshing = null;
      if (!requestMatchesAuthority(
        request,
        baseUrlResolver?.call() ?? _baseUrl,
      )) {
        return handler.next(_authorityRejected(request));
      }
      if (!_validRefresh(context)) {
        return handler.next(networkGate!.cancelled(request));
      }
      if (updated == null) {
        if (!_sameSession(await _storage.read(), tokens)) {
          return handler.next(_authorityRejected(request));
        }
        await _storage.clear();
        if (_validRefresh(context)) _notifyExpired();
        return handler.next(err);
      }
      request.extra['retried'] = true;
      request.headers['Authorization'] = 'Bearer ${updated.accessToken}';
      final response = await _dio.fetch<dynamic>(request);
      if (!_validRefresh(context)) {
        return handler.next(networkGate!.cancelled(request));
      }
      handler.resolve(response);
    } catch (_) {
      _refreshing = null;
      // Authority/maintenance changes are not expiry; retain original credentials.
      if (!requestMatchesAuthority(
        request,
        baseUrlResolver?.call() ?? _baseUrl,
      )) {
        return handler.next(_authorityRejected(request));
      }
      if (!_validRefresh(context)) {
        return handler.next(networkGate!.cancelled(request));
      }
      if (attemptedTokens == null ||
          !_sameSession(await _storage.read(), attemptedTokens)) {
        return handler.next(_authorityRejected(request));
      }
      await _storage.clear();
      if (_validRefresh(context)) _notifyExpired();
      handler.next(err);
    }
  }

  bool _sameSession(SessionTokens? a, SessionTokens? b) =>
      a != null &&
      b != null &&
      a.authority == b.authority &&
      a.accessToken == b.accessToken &&
      a.refreshToken == b.refreshToken;

  void _notifyExpired() {
    if (_expiredNotified) return;
    _expiredNotified = true;
    onSessionExpired?.call();
  }

  // Existing guest-session transport is anonymous. Never mix a saved account
  // bearer/refresh with guest creation or validation, even on the same issuer.
  bool _isGuestSessionRoute(RequestOptions request) =>
      const ['GET', 'POST'].contains(request.method.toUpperCase()) &&
      request.uri.path ==
          '${Uri.parse(request.baseUrl).path.replaceFirst(RegExp(r'/+$'), '')}/guest/sessions';

  bool _isPublicAuthRoute(String path) =>
      path.endsWith('/auth/login') ||
      path.endsWith('/auth/register') ||
      path.endsWith('/auth/refresh') ||
      path.endsWith('/auth/logout');

  Future<SessionTokens?> _refresh(
    SessionTokens before,
    Object? context,
    String authority,
  ) async {
    if (!_validRefresh(context)) return null;
    try {
      final response = await _refreshDio.post<Map<String, dynamic>>(
        '$authority/auth/refresh',
        data: {'refreshToken': before.refreshToken},
        options: Options(followRedirects: false),
      );
      if (!_validRefresh(context) ||
          normalizeApiBaseUrl(baseUrlResolver?.call() ?? _baseUrl) !=
              normalizeApiBaseUrl(authority)) {
        return null;
      }
      final body = response.data;
      final access = body?['accessToken'];
      final refresh = body?['refreshToken'];
      if (access is! String || refresh is! String) return null;
      final tokens = SessionTokens(
        accessToken: access,
        refreshToken: refresh,
        authority: normalizeApiBaseUrl(authority),
      );
      if (!_sameSession(await _storage.read(), before)) {
        throw _SessionSuperseded();
      }
      final storage = _storage;
      if (storage is ConditionalSessionStorage) {
        if (!await (storage as ConditionalSessionStorage).replaceIfCurrent(
          before,
          tokens,
        )) {
          throw _SessionSuperseded();
        }
      } else {
        await storage.write(tokens);
      }
      return _validRefresh(context) ? tokens : null;
    } on DioException {
      return null;
    }
  }
}
