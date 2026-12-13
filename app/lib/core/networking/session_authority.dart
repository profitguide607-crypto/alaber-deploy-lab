import 'package:dio/dio.dart';

import '../session/session_storage.dart';
import 'api_client.dart';

/// Exact issuing API scope, including scheme, port and API path. A saved token
/// without a documented issuer remains retained but cannot leave this device.
bool sessionMatchesAuthority(SessionTokens tokens, String authority) =>
    tokens.authority != null &&
    normalizeApiBaseUrl(tokens.authority!) == normalizeApiBaseUrl(authority) &&
    normalizeApiBaseUrl(authority) != null;

bool requestMatchesAuthority(RequestOptions request, String authority) {
  final canonical = normalizeApiBaseUrl(authority);
  if (canonical == null || normalizeApiBaseUrl(request.baseUrl) != canonical) {
    return false;
  }
  final issuer = Uri.parse(canonical);
  final target = request.uri;
  final prefix = issuer.path.replaceFirst(RegExp(r'/+$'), '');
  final secure =
      issuer.scheme == 'https' ||
      ['localhost', '127.0.0.1', '::1'].contains(issuer.host);
  return secure &&
      !target.pathSegments.any(
        (segment) => segment == '.' || segment == '..',
      ) &&
      target.scheme == issuer.scheme &&
      target.host == issuer.host &&
      target.port == issuer.port &&
      target.userInfo.isEmpty &&
      !target.hasFragment &&
      (target.path == prefix || target.path.startsWith('$prefix/'));
}
