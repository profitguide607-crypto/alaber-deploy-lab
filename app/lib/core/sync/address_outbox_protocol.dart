import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

abstract final class AddressOutboxProtocol {
  static const name = 'address-outbox-v1';
  static String newId(String prefix) =>
      '$prefix-${List.generate(20, (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0')).join()}';
  static bool validId(Object? value) =>
      value is String &&
      RegExp(r'^[A-Za-z0-9][A-Za-z0-9._:-]{0,79}$').hasMatch(value);
  static bool validRevision(Object? value) =>
      value is String && RegExp(r'^[a-f0-9]{64}$').hasMatch(value);

  static Map<String, dynamic> fields({
    required String recipient,
    required String phone,
    required String countryCode,
    required String city,
    required String addressLine,
  }) {
    final row = {
      'recipient': recipient.trim(),
      'phone': phone.trim(),
      'countryCode': countryCode.trim().toUpperCase(),
      'city': city.trim(),
      'addressLine': addressLine.trim(),
    };
    final contact = RegExp(r'^(?:\+?[1-9]\d{6,14}|[^\s@]+@[^\s@]+\.[^\s@]+)$');
    if (row['recipient']!.length < 2 ||
        row['recipient']!.length > 120 ||
        row['phone']!.length > 254 ||
        !contact.hasMatch(row['phone']!) ||
        !RegExp(r'^[A-Z]{2}$').hasMatch(row['countryCode']!) ||
        row['city']!.length < 2 ||
        row['city']!.length > 100 ||
        row['addressLine']!.length < 5 ||
        row['addressLine']!.length > 500) {
      throw StateError(
        'تحقق من اسم المستلم ورقم التواصل والدولة والمدينة والعنوان',
      );
    }
    return row;
  }

  static String fingerprint(Map<String, dynamic> command) {
    final f = command['fields'] as Map?;
    return sha256
        .convert(
          utf8.encode(
            jsonEncode([
              name,
              command['actorId'],
              command['action'],
              command['id'],
              command['expectedRevision'],
              f == null
                  ? null
                  : [
                      f['recipient'],
                      f['phone'],
                      f['countryCode'],
                      f['city'],
                      f['addressLine'],
                    ],
            ]),
          ),
        )
        .toString();
  }

  static Map<String, dynamic> command({
    required String actor,
    required String action,
    required String id,
    Map<String, dynamic>? fields,
    String? revision,
  }) {
    if (!validId(id) ||
        !const ['create', 'update', 'delete'].contains(action) ||
        (action != 'create' && !validRevision(revision))) {
      throw StateError('حدّث العنوان وراجع آخر نسخة قبل تعديله');
    }
    final result = <String, dynamic>{
      'protocol': name,
      'actorId': actor,
      'action': action,
      'id': id,
      'expectedRevision': revision,
      'fields': fields,
    };
    result['requestHash'] = fingerprint(result);
    return result;
  }
}
