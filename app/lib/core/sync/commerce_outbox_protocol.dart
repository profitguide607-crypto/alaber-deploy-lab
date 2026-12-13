import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'address_outbox_protocol.dart';

abstract final class CommerceOutboxProtocol {
  static const cart = 'cart-outbox-v1';
  static const checkout = 'checkout-outbox-v1';
  static String digest(Object value) =>
      sha256.convert(utf8.encode(jsonEncode(value))).toString();
  static Map<String, dynamic> cartCommand({
    required String actor,
    required String action,
    required String company,
    required String warehouse,
    required String variant,
    required int quantity,
    required String revision,
  }) => {
    'protocol': cart,
    'actorId': actor,
    'action': action,
    'companyId': company,
    'warehouseId': warehouse,
    'variantId': variant,
    'quantity': quantity,
    'expectedRevision': revision,
  };
  static String fingerprint(Map<String, dynamic> c) => c['protocol'] == cart
      ? digest([
          cart,
          c['actorId'],
          c['action'],
          c['companyId'],
          c['warehouseId'],
          c['variantId'],
          c['quantity'],
          c['expectedRevision'],
        ])
      : digest(c);
  static bool revision(Object? value) =>
      AddressOutboxProtocol.validRevision(value);
  static String revisionKey(String actor) => 'cart_revision_v1:$actor';
}
