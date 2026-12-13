import 'dart:convert';

import '../session/guest_authority_binding.dart';
import 'commerce_outbox_protocol.dart';

/// One domain command in the EXISTING outbox. Never contains the guest bearer,
/// a phone number/password, financial data or a second account/session.
abstract final class GuestLinkProtocol {
  static const entity = 'guest_account_link_attempt';
  static const protocol = 'guest-account-link-v1';
  static String entityId(GuestBindingScope scope, String serverGuest) =>
      'guest-link:${CommerceOutboxProtocol.digest([scope.storageScope, serverGuest])}';

  static String fingerprint(Map<String, dynamic> command) =>
      CommerceOutboxProtocol.digest([
        protocol,
        command['authority'],
        command['actorId'],
        command['principalId'],
        command['serverGuestId'],
        command['companyId'],
        command['warehouseId'],
        command['expectedCartRevision'],
        command['expectedGuestRevision'],
        command['expectedCartLines'],
        command['expectedOrderCount'],
        command['confirmed'],
      ]);

  static void validate(Map<String, dynamic> c) {
    final keys = {
      'protocol',
      'authority',
      'actorId',
      'principalId',
      'serverGuestId',
      'companyId',
      'warehouseId',
      'expectedCartRevision',
      'expectedGuestRevision',
      'expectedCartLines',
      'expectedOrderCount',
      'confirmed',
    };
    if (c.length != keys.length ||
        !c.keys.every(keys.contains) ||
        c['protocol'] != protocol ||
        c['confirmed'] != true ||
        !['actorId', 'serverGuestId'].every(
          (k) =>
              c[k] is String &&
              RegExp(r'^[A-Za-z0-9._:-]{1,80}$').hasMatch(c[k] as String),
        ) ||
        !['expectedCartRevision', 'expectedGuestRevision'].every(
          (k) =>
              c[k] is String &&
              RegExp(r'^[a-f0-9]{64}$').hasMatch(c[k] as String),
        ) ||
        ![
          'expectedCartLines',
          'expectedOrderCount',
        ].every((k) => c[k] is int && c[k] >= 0 && c[k] <= 9007199254740991)) {
      throw const FormatException('guest_link_command_invalid');
    }
    scope(c);
  }

  static GuestBindingScope scope(Map<String, dynamic> c) => GuestBindingScope(
    authority: c['authority'] as String,
    principalId: c['principalId'] as String,
    companyId: c['companyId'] as String,
    warehouseId: c['warehouseId'] as String,
  );

  static Map<String, dynamic> command(Object? payload) {
    final value = payload is String ? jsonDecode(payload) : payload;
    if (value is! Map || value['_guest_link_command'] is! Map) {
      throw const FormatException('guest_link_envelope_invalid');
    }
    final c = Map<String, dynamic>.from(value['_guest_link_command'] as Map);
    validate(c);
    if (value['owner_account_id'] != c['actorId'] ||
        value['company_id'] != c['companyId'] ||
        value['warehouse_id'] != c['warehouseId']) {
      throw const FormatException('guest_link_owner_mismatch');
    }
    return c;
  }
}
