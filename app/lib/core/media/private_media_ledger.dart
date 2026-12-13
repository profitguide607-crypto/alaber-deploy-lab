import 'dart:convert';
import 'dart:typed_data';

import '../database/local_database.dart';
import 'private_media_crypto.dart';

// Local-only ciphertext namespaces. NOT registered as generic sync entities.
const privateMediaObjectType = 'private_media_cipher_v1';
const privateMediaReceiptType = 'private_media_receipt_v1';
const privateMediaAuditType = 'private_media_audit_v1';

class PrivateMediaLedger {
  PrivateMediaLedger(this.db);
  final LocalDatabase db;
  final _cipher = PrivateMediaCipher();
  String id(String scope, String operation) => '$scope:$operation';
  Map<String, dynamic>? record(String type, String key) {
    final row = db.entityRecord(type, key);
    if (row == null) return null;
    if (row['deleted'] != 0 || row['version'] != 1) privateMediaConflict();
    return Map<String, dynamic>.from(
      jsonDecode(row['payload_json'] as String) as Map,
    );
  }

  List<Map<String, dynamic>> history(String scope, Uint8List key) {
    final grouped = <String, Map<String, Map<String, dynamic>>>{};
    for (final type in [
      privateMediaObjectType,
      privateMediaReceiptType,
      privateMediaAuditType,
    ]) {
      for (final row in db.entityRecords(type)) {
        final identifier = row['entity_id'] as String;
        if (!identifier.startsWith('$scope:')) continue;
        final value = record(type, identifier)!;
        grouped.putIfAbsent(identifier, () => {})[type] = value;
      }
    }
    final entries = <Map<String, dynamic>>[];
    for (final pair in grouped.entries) {
      final rows = pair.value;
      if (rows.length != 3) privateMediaConflict();
      final object = rows[privateMediaObjectType]!,
          receipt = rows[privateMediaReceiptType]!,
          audit = rows[privateMediaAuditType]!;
      final proof = receipt['proof'],
          body = Map<String, dynamic>.of(receipt)..remove('proof');
      if (!_cipher.authentic(key, 'receipt', body, proof) ||
          !_cipher.authentic(key, 'audit', body, audit['proof']) ||
          audit.length != 2 ||
          audit['receipt_hash'] != privateMediaHash(receipt) ||
          body.length != 9 ||
          body['protocol'] != 'private-media-stored-v1' ||
          body['scope'] != scope ||
          id(scope, '${body['operation']}') != pair.key ||
          body['cipher_hash'] != privateMediaHash(object) ||
          body['stored'] != true ||
          body['network_sent'] != false ||
          body['sequence'] is! int) {
        privateMediaConflict();
      }
      entries.add(receipt);
    }
    entries.sort(
      (a, b) => (a['sequence'] as int).compareTo(b['sequence'] as int),
    );
    var previous = '0' * 64;
    final commands = <Object?>{}, operations = <Object?>{};
    for (var i = 0; i < entries.length; i++) {
      final row = entries[i];
      if (row['sequence'] != i + 1 ||
          row['previous'] != previous ||
          !commands.add(row['command']) ||
          !operations.add(row['operation'])) {
        privateMediaConflict();
      }
      previous = privateMediaHash(row);
    }
    return entries;
  }

  String head(String scope, Uint8List key) {
    final entries = history(scope, key);
    return entries.isEmpty ? '0' * 64 : privateMediaHash(entries.last);
  }

  Map<String, dynamic> append(
    String scope,
    Uint8List key,
    String operation,
    String command,
    String previous,
    Map<String, dynamic> object,
  ) {
    return db.transaction(() {
      final entries = history(scope, key);
      final latest = entries.isEmpty
          ? '0' * 64
          : privateMediaHash(entries.last);
      if (latest != previous ||
          entries.any(
            (r) => r['command'] == command || r['operation'] == operation,
          )) {
        privateMediaConflict();
      }
      final identifier = id(scope, operation);
      for (final type in [
        privateMediaObjectType,
        privateMediaReceiptType,
        privateMediaAuditType,
      ]) {
        if (db.entityRecord(type, identifier) != null) privateMediaConflict();
      }
      final body = <String, dynamic>{
        'protocol': 'private-media-stored-v1',
        'scope': scope,
        'operation': operation,
        'command': command,
        'sequence': entries.length + 1,
        'previous': previous,
        'cipher_hash': privateMediaHash(object),
        'stored': true,
        'network_sent': false,
      };
      final receipt = {
        ...body,
        'proof': _cipher.authenticate(key, 'receipt', body),
      };
      db.upsertEntityRecord(
        entityType: privateMediaObjectType,
        entityId: identifier,
        version: 1,
        payload: object,
      );
      db.upsertEntityRecord(
        entityType: privateMediaReceiptType,
        entityId: identifier,
        version: 1,
        payload: receipt,
      );
      db.upsertEntityRecord(
        entityType: privateMediaAuditType,
        entityId: identifier,
        version: 1,
        payload: {
          'receipt_hash': privateMediaHash(receipt),
          'proof': _cipher.authenticate(key, 'audit', body),
        },
      );
      final check = history(scope, key);
      if (check.length != entries.length + 1 ||
          privateMediaHash(check.last) != privateMediaHash(receipt)) {
        privateMediaConflict();
      }
      return receipt;
    });
  }

  Map<String, dynamic> sealed(String scope, String operation, Uint8List key) {
    if (!history(scope, key).any((r) => r['operation'] == operation)) {
      privateMediaConflict();
    }
    return record(privateMediaObjectType, id(scope, operation))!;
  }
}
