import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';

/// A 404, timeout, redirect, permission error or missing body never releases an intent.
abstract final class CommandDecision {
  static String hash(Map<String, dynamic> input) {
    Object? sorted(Object? value) {
      if (value == null || value is String || value is bool) return value;
      if (value is int && value.abs() <= 9007199254740991) return value;
      if (value is List) return value.map(sorted).toList();
      if (value is Map) {
        final keys = value.keys.cast<String>().toList()..sort();
        return {for (final key in keys) key: sorted(value[key])};
      }
      throw const FormatException('unsupported_command_json');
    }

    return sha256.convert(utf8.encode(jsonEncode(sorted(input)))).toString();
  }

  static Future<Map<String, dynamic>> fetch(
    Dio dio, {
    required String company,
    required String actor,
    required String family,
    required String resource,
    required String action,
    required String key,
    required Map<String, dynamic> input,
  }) async {
    String enc(String value) => Uri.encodeComponent(value);
    final response = await dio.get<Map<String, dynamic>>(
      '/companies/${enc(company)}/command-decisions/${enc(family)}/${enc(resource)}/${enc(key)}',
      queryParameters: {'action': action},
      options: Options(followRedirects: false, maxRedirects: 0),
    );
    final row = response.data;
    if (row == null ||
        row['protocol'] != 'command-decision-v1' ||
        row['companyId'] != company ||
        row['actorId'] != actor ||
        row['family'] != family ||
        row['resourceId'] != resource ||
        row['action'] != action ||
        row['key'] != key ||
        row['requestHash'] != hash(input)) {
      throw const FormatException('command_decision_scope_mismatch');
    }
    final applied =
        row['outcome'] == 'applied' &&
        row['effectCommitted'] == true &&
        row['statusCode'] == 200 &&
        row['result'] is Map;
    final rejected =
        row['outcome'] == 'rejected' &&
        row['effectCommitted'] == false &&
        [400, 404, 409].contains(row['statusCode']) &&
        row['result'] == null &&
        row['errorCode'] == 'command_rejected_no_effect';
    if (!applied && !rejected) {
      throw const FormatException('command_decision_invalid');
    }
    return row;
  }
}
