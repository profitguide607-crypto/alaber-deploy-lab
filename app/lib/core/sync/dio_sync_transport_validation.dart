part of 'dio_sync_transport.dart';

extension _SyncWireValidation on DioSyncTransport {
  SyncRemoteEntity _remote(Map<String, dynamic> row) {
    final type = row['entityType'],
        id = row['entityId'],
        version = row['version'];
    if (type is! String ||
        type.isEmpty ||
        type.length > 120 ||
        id is! String ||
        id.isEmpty ||
        id.length > 160 ||
        version is! int ||
        version < 0 ||
        version > 9007199254740991 ||
        row['payload'] is! Map ||
        (row['deleted'] != null && row['deleted'] is! bool)) {
      throw const FormatException('sync_remote_entity_invalid');
    }
    return SyncRemoteEntity(
      entityType: type,
      entityId: id,
      version: version,
      payload: Map<String, dynamic>.from(row['payload'] as Map),
      deleted: row['deleted'] == true,
    );
  }

  List<Map<String, dynamic>> _list(Object? value) {
    if (value is! List ||
        value.length > 500 ||
        value.any((row) => row is! Map)) {
      throw const FormatException('sync_response_list_invalid');
    }
    return value.map((row) => Map<String, dynamic>.from(row as Map)).toList();
  }

  Map<String, dynamic>? _map(Object? value) =>
      value is Map ? value.cast<String, dynamic>() : null;

  String _string(Object? value, String fallback) =>
      value is String && value.isNotEmpty ? value : fallback;

  int _int(Object? value) => value is num ? value.toInt() : 0;
}
