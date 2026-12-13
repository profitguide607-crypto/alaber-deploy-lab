import 'dart:convert';

import '../networking/api_client.dart';

/// Transport credential scope, NOT a second account/session or phone proof.
class GuestBindingScope {
  GuestBindingScope({
    required String authority,
    required this.principalId,
    required this.companyId,
    required this.warehouseId,
  }) : authority = requireValidApiBaseUrl(authority) {
    final uri = Uri.parse(this.authority);
    if ((uri.scheme != 'https' &&
            !['localhost', '127.0.0.1', '::1'].contains(uri.host)) ||
        !principalId.startsWith('guest:') ||
        principalId.length > 220 ||
        principalId.contains(RegExp(r'[\s\x00-\x1f]')) ||
        [
          companyId,
          warehouseId,
        ].any((v) => v.isEmpty || v.trim() != v || v.length > 80)) {
      throw const FormatException('guest_binding_scope_invalid');
    }
  }
  final String authority, principalId, companyId, warehouseId;
  String get storageScope =>
      jsonEncode([authority, principalId, companyId, warehouseId]);
}

class GuestAuthorityBinding {
  GuestAuthorityBinding._(
    this.scope,
    this.token,
    this.serverGuestId,
    this.expiresAt,
  );
  final GuestBindingScope scope;
  final String token, serverGuestId;
  final DateTime expiresAt;

  static GuestAuthorityBinding parse(String encoded, GuestBindingScope scope) {
    final value = jsonDecode(encoded);
    if (value is! Map ||
        value['schema'] != 1 ||
        value['scope'] != scope.storageScope ||
        value['token'] is! String ||
        !RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(value['token'] as String) ||
        value['serverGuestId'] is! String ||
        !RegExp(r'^[A-Za-z0-9._:-]{1,80}$')
            .hasMatch(value['serverGuestId'] as String) ||
        value['expiresAt'] is! String) {
      throw const FormatException('guest_binding_record_invalid');
    }
    final expiry = DateTime.tryParse(value['expiresAt'] as String);
    if (expiry == null || !expiry.isUtc) {
      throw const FormatException('guest_binding_expiry_invalid');
    }
    return GuestAuthorityBinding._(
      scope,
      value['token'] as String,
      value['serverGuestId'] as String,
      expiry,
    );
  }

  static GuestAuthorityBinding fromServer(
    Map<String, dynamic> response,
    GuestBindingScope scope,
  ) {
    if (response['companyId'] != scope.companyId ||
        response['warehouseId'] != scope.warehouseId) {
      throw const FormatException('guest_binding_ack_scope_mismatch');
    }
    final binding = parse(
      jsonEncode({
        'schema': 1,
        'scope': scope.storageScope,
        'token': response['sessionToken'],
        'serverGuestId': response['guestSessionId'],
        'expiresAt': response['expiresAt'],
      }),
      scope,
    );
    binding.requireUnexpired();
    if (binding.expiresAt.isAfter(
      DateTime.now().toUtc().add(const Duration(days: 4)),
    )) {
      throw const FormatException('guest_binding_expiry_invalid');
    }
    return binding;
  }

  void requireUnexpired() {
    if (!expiresAt.isAfter(DateTime.now().toUtc())) {
      throw StateError('guest_binding_expired_review_required');
    }
  }

  String encode() => jsonEncode({
    'schema': 1,
    'scope': scope.storageScope,
    'token': token,
    'serverGuestId': serverGuestId,
    'expiresAt': expiresAt.toIso8601String(),
  });
}
