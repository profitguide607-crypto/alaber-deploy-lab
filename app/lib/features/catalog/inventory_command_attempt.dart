import 'dart:convert';

enum InventoryCommandOutcome { posted, pending, unpostedLocal }

/// One panel's retained attempt, NOT a durable journal or a stock-posting engine.
/// Any uncertain reply locks this attempt for review, including sync-pending.
/// No automatic retry: an outbox worker may already own the original key.
class InventoryCommandAttempt {
  String? key, _encoded;
  bool busy = false, reviewRequired = false, _disposed = false;
  bool get blocked => busy || reviewRequired || _disposed;
  void dispose() => _disposed = true;
  Future<InventoryCommandOutcome?> run({
    required String company,
    required String warehouse,
    required String? variant,
    required String currency,
    required bool receipt,
    required Map<String, dynamic> data,
    required String Function() newKey,
    required bool Function() isCurrent,
    required Future<Map<String, dynamic>> Function(String, Map<String, dynamic>)
    send,
  }) async {
    if (blocked) return null;
    // JSON roundtrip freezes nested arrays against late form edits.
    Object? freeze(Object? value) => value is Map
        ? Map<String, dynamic>.unmodifiable(
            value.map((k, v) => MapEntry(k as String, freeze(v))),
          )
        : value is List
        ? List.unmodifiable(value.map(freeze))
        : value;
    final wire = freeze(jsonDecode(jsonEncode(data))) as Map<String, dynamic>;
    final encoded = jsonEncode({
      'company': company,
      'warehouse': warehouse,
      'variant': variant,
      'receipt': receipt,
      'currency': currency,
      'data': wire,
    });
    bool current() {
      try {
        return !_disposed && isCurrent();
      } catch (_) {
        return false;
      }
    }

    if (!current()) {
      reviewRequired = true;
      throw StateError('inventory_command_context_changed');
    }
    if (_encoded != null && _encoded != encoded) {
      reviewRequired = true;
      throw StateError('inventory_attempt_payload_changed');
    }
    _encoded = encoded;
    key ??= newKey();
    if (key!.length < 16 || key!.length > 128) {
      reviewRequired = true;
      throw StateError('inventory_attempt_key_invalid');
    }
    busy = true;
    try {
      final row = await send(key!, wire);
      if (!current()) throw StateError('inventory_command_context_changed');
      final result = InventoryCommandReply.verify(
        row,
        company: company,
        warehouse: warehouse,
        variant: variant,
        currency: currency,
        receipt: receipt,
        data: wire,
        key: key!,
      );
      if (result == InventoryCommandOutcome.posted) {
        // Only exact acknowledged posting consumes this in-memory attempt.
        key = null;
        _encoded = null;
      } else {
        reviewRequired = true;
      }
      return result;
    } catch (_) {
      reviewRequired = true;
      rethrow;
    } finally {
      busy = false;
    }
  }
}

abstract final class InventoryCommandReply {
  static bool _id(Object? value) =>
      value is String && value.trim().isNotEmpty && value == value.trim();
  static bool _safe(Object? value) =>
      value is int && value >= 0 && value <= 9007199254740991;
  static InventoryCommandOutcome verify(
    Map<String, dynamic> row, {
    required String company,
    required String warehouse,
    required String? variant,
    required String currency,
    required bool receipt,
    required Map<String, dynamic> data,
    required String key,
  }) {
    Never bad() => throw const FormatException('inventory_ack_unverified');
    for (final item in {
      'company_id': company,
      'companyId': company,
      'warehouse_id': warehouse,
      'warehouseId': warehouse,
      'variant_id': variant,
      'variantId': variant,
      'idempotencyKey': key,
      'idempotency_key': key,
    }.entries) {
      if (row[item.key] != null && row[item.key] != item.value) bad();
    }
    if (row['unposted_local'] == true) {
      final details = row['pending_details'];
      if (row['posted'] != false ||
          row['local_only'] != true ||
          row['local_pending'] != true ||
          row['company_id'] != company ||
          row['warehouse_id'] != warehouse ||
          details is! Map ||
          details['idempotency_key'] != key ||
          details['posted'] != false ||
          details['status'] != 'unposted_local') {
        bad();
      }
      return InventoryCommandOutcome.unpostedLocal;
    }
    if (row['local_pending'] == true && row['requires_online_commit'] == true) {
      if (row['companyId'] != company ||
          row['warehouseId'] != warehouse ||
          row['idempotencyKey'] != key ||
          row['posted'] == true) {
        bad();
      }
      return InventoryCommandOutcome.pending;
    }
    for (final flag in [
      'local_pending',
      'pending',
      'unposted_local',
      'local_only',
      'requires_online_commit',
    ]) {
      if (row[flag] != null && row[flag] != false && row[flag] != 0) bad();
    }
    if (!_id(row['id']) ||
        !_id(row['receiptNumber']) ||
        currency.isEmpty ||
        row['currency'] != currency ||
        row['posted'] == false) {
      bad();
    }
    if (receipt) {
      if (row['companyId'] != company ||
          row['warehouseId'] != warehouse ||
          row['type'] != data['type'] ||
          row['lines'] is! List ||
          data['lines'] is! List) {
        bad();
      }
      final expected = data['lines'] as List;
      final actual = row['lines'] as List;
      if (expected.isEmpty || actual.length != expected.length) bad();
      final seen = <String>{};
      var net = BigInt.zero;
      for (final line in actual) {
        if (line is! Map ||
            !_id(line['variantId']) ||
            !seen.add(line['variantId'])) {
          bad();
        }
        final matches = expected
            .whereType<Map>()
            .where((v) => v['variantId'] == line['variantId'])
            .toList();
        if (matches.length != 1 ||
            line['quantity'] != matches.single['quantity'] ||
            line['unitCostMinor'] != matches.single['unitCostMinor'] ||
            !_safe(line['quantity']) ||
            line['quantity'] == 0 ||
            !_safe(line['unitCostMinor'])) {
          bad();
        }
        net +=
            BigInt.from(line['quantity']) * BigInt.from(line['unitCostMinor']);
      }
      if (!_safe(row['netMinor']) ||
          !_safe(row['taxMinor']) ||
          !_safe(row['totalMinor']) ||
          BigInt.from(row['netMinor']) != net ||
          BigInt.from(row['netMinor']) + BigInt.from(row['taxMinor']) !=
              BigInt.from(row['totalMinor'])) {
        bad();
      }
    } else {
      if (row['type'] != 'adjustment' ||
          row['variantId'] != variant ||
          row['direction'] != data['direction'] ||
          row['quantity'] != data['quantity'] ||
          !_safe(row['quantity']) ||
          row['quantity'] == 0 ||
          !_safe(row['unitCostMinor']) ||
          (data.containsKey('unitCostMinor') &&
              row['unitCostMinor'] != data['unitCostMinor']) ||
          !_safe(row['totalMinor']) ||
          BigInt.from(row['quantity']) * BigInt.from(row['unitCostMinor']) !=
              BigInt.from(row['totalMinor'])) {
        bad();
      }
    }
    // The server does not echo key/reference/journal for every action. This is
    // exact available-response matching, not independent stock/ledger evidence.
    return InventoryCommandOutcome.posted;
  }
}
