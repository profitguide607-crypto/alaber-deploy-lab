import 'dart:convert';

class OfflineMutationScope {
  OfflineMutationScope({
    required String userId,
    required String companyId,
    String? warehouseId,
  }) : userId = _required(userId, 'userId'),
       companyId = _required(companyId, 'companyId'),
       warehouseId = warehouseId == null || warehouseId.trim().isEmpty
           ? null
           : _required(warehouseId, 'warehouseId');

  final String userId;
  final String companyId;
  final String? warehouseId;

  /// A stable, collision-resistant scope component; LocalEntityStore encodes it
  /// again when composing the final SQLite entity key.
  String get key => [
    'offline-v1',
    _encode(userId),
    _encode(companyId),
    _encode(warehouseId ?? ''),
  ].join(':');

  static String _encode(String value) =>
      base64Url.encode(utf8.encode(value));

  static String _required(String value, String name) {
    if (RegExp(r'[\x00-\x1F\x7F]').hasMatch(value)) {
      throw ArgumentError.value(value, name);
    }
    final normalized = value.trim();
    if (normalized.isEmpty) {
      throw ArgumentError.value(value, name);
    }
    return normalized;
  }
}

class OfflineMutationCommand {
  OfflineMutationCommand({
    required this.entityType,
    required this.entityId,
    required this.operation,
    required this.operationId,
    required this.payload,
    required this.scope,
    this.version,
  }) {
    for (final entry in <String, String>{
      'entityType': entityType,
      'entityId': entityId,
      'operation': operation,
      'operationId': operationId,
    }.entries) {
      if (entry.value.trim().isEmpty ||
          RegExp(r'[\x00-\x1F\x7F]').hasMatch(entry.value)) {
        throw ArgumentError.value(entry.value, entry.key);
      }
    }
    if (version != null && version! < 1) {
      throw ArgumentError.value(version, 'version');
    }
  }

  final String entityType;
  final String entityId;
  final String operation;
  final String operationId;
  final Map<String, dynamic> payload;
  final OfflineMutationScope scope;
  final int? version;
}

class OfflineMutationReceipt {
  const OfflineMutationReceipt({
    required this.entityId,
    required this.operationId,
    required this.requestHash,
    required this.version,
  });

  final String entityId;
  final String operationId;
  final String requestHash;
  final int version;
}
