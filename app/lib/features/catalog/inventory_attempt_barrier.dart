import 'dart:convert';

/// Safety metadata only, never a movement, receipt, retry or bank evidence.
/// A surviving reservation blocks fresh keys until explicit future reconciliation.
abstract final class InventoryAttemptBarrier {
  static const type = 'inventory_command_attempt';
  static const protocol = 'inventory_attempt_barrier_v1';
  static String recordId(String company, String key) =>
      jsonEncode([company, key]);

  static bool needsReview({
    required String company,
    required String warehouse,
    required Iterable<Map<String, dynamic>> attempts,
    required Iterable<Map<String, dynamic>> movements,
    required Iterable<Map<String, dynamic>> operations,
  }) {
    bool relevant(Map<String, dynamic> row) {
      final owners = [
        row['company_id'],
        row['companyId'],
      ].where((v) => v != null).toSet();
      // Malformed ownership is not permission to issue a new key.
      if (owners.isEmpty ||
          owners.length != 1 ||
          owners.single is! String ||
          (owners.single as String).isEmpty) {
        return true;
      }
      if (owners.single != company) return false;
      final places = [
        row['warehouse_id'],
        row['warehouseId'],
      ].where((v) => v != null).toSet();
      return places.isEmpty ||
          places.length != 1 ||
          places.single is! String ||
          (places.single as String).isEmpty ||
          places.single == warehouse;
    }

    for (final row in attempts) {
      if (!relevant(row)) continue;
      if (row['company_id'] != company ||
          row['warehouse_id'] != warehouse ||
          (row['companyId'] != null && row['companyId'] != company) ||
          (row['warehouseId'] != null && row['warehouseId'] != warehouse) ||
          row['protocol'] != protocol ||
          row['status'] != 'response_verified' ||
          row['key'] is! String ||
          (row['key'] as String).length < 16 ||
          (row['key'] as String).length > 128 ||
          row['receipt_id'] is! String ||
          (row['receipt_id'] as String).isEmpty) {
        return true;
      }
    }
    for (final row in movements) {
      if (relevant(row) &&
          (row['unposted_local'] == true ||
              row['unposted_local'] == 1 ||
              row['posted'] == false ||
              row['posted'] == 0 ||
              row['local_pending'] == true ||
              row['local_pending'] == 1)) {
        return true;
      }
    }
    // Rows come from a read-only query covering all non-applied states,
    // including sending, conflict, dead-letter and not-yet-due retries.
    for (final row in operations) {
      try {
        final payload = jsonDecode(row['payload_json'] as String);
        if (payload is! Map || relevant(Map<String, dynamic>.from(payload))) {
          return true;
        }
      } catch (_) {
        return true;
      }
    }
    return false;
  }

  static Map<String, dynamic> reservation({
    required String company,
    required String warehouse,
    required String actor,
    required String key,
    required String currency,
    required String base,
    required bool receipt,
    required String? variant,
    required Map<String, dynamic> data,
  }) {
    if ([company, warehouse, actor, currency, base].any((v) => v.isEmpty) ||
        key.length < 16 ||
        key.length > 128) {
      throw StateError('inventory_barrier_identity_invalid');
    }
    return jsonDecode(
      jsonEncode({
        'protocol': protocol,
        'company_id': company,
        'warehouse_id': warehouse,
        'actor_id': actor,
        'key': key,
        'currency': currency,
        'base': base,
        'receipt': receipt,
        'variant_id': variant,
        'data': data,
        'status': 'review_required',
      }),
    ) as Map<String, dynamic>;
  }

  static void verifyReadback(Map<String, dynamic> expected, Object? readback) {
    if (jsonEncode(readback) != jsonEncode(expected)) {
      throw StateError('inventory_barrier_readback_failed');
    }
  }
}
