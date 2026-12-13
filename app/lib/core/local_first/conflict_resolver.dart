import 'dart:convert';
import 'dart:math';

import 'package:sqlite3/common.dart';

/// How a divergent write is settled.
///
/// `manual` is not a fallback for laziness: for a journal entry or an invoice,
/// silently picking a side is how books stop reconciling. Those entities are
/// parked for a human and surfaced in the pending-decisions list.
enum ConflictPolicy { serverWins, clientWins, fieldMerge, manual }

ConflictPolicy conflictPolicyFromName(String name) => switch (name) {
  'server_wins' => ConflictPolicy.serverWins,
  'client_wins' => ConflictPolicy.clientWins,
  'field_merge' => ConflictPolicy.fieldMerge,
  'manual' => ConflictPolicy.manual,
  _ => throw ArgumentError.value(name, 'policy'),
};

String conflictPolicyName(ConflictPolicy policy) => switch (policy) {
  ConflictPolicy.serverWins => 'server_wins',
  ConflictPolicy.clientWins => 'client_wins',
  ConflictPolicy.fieldMerge => 'field_merge',
  ConflictPolicy.manual => 'manual',
};

class ConflictRecord {
  const ConflictRecord({
    required this.id,
    required this.operationId,
    required this.entityType,
    required this.entityId,
    required this.policy,
    required this.clientPayload,
    required this.serverPayload,
    required this.createdAtMs,
    this.mergedPayload,
    this.resolvedAtMs,
  });

  final String id;
  final String operationId;
  final String entityType;
  final String entityId;
  final ConflictPolicy policy;
  final Map<String, dynamic> clientPayload;
  final Map<String, dynamic> serverPayload;
  final Map<String, dynamic>? mergedPayload;
  final int createdAtMs;
  final int? resolvedAtMs;

  bool get isResolved => resolvedAtMs != null;

  factory ConflictRecord.fromRow(Map<String, Object?> row) => ConflictRecord(
    id: row['id']! as String,
    operationId: row['operation_id']! as String,
    entityType: row['entity_type']! as String,
    entityId: row['entity_id']! as String,
    policy: conflictPolicyFromName(row['policy']! as String),
    clientPayload: jsonDecode(row['client_payload_json']! as String)
        as Map<String, dynamic>,
    serverPayload: jsonDecode(row['server_payload_json']! as String)
        as Map<String, dynamic>,
    mergedPayload: row['merged_payload_json'] == null
        ? null
        : jsonDecode(row['merged_payload_json']! as String)
              as Map<String, dynamic>,
    createdAtMs: (row['created_at_ms']! as num).toInt(),
    resolvedAtMs: (row['resolved_at_ms'] as num?)?.toInt(),
  );
}

/// Records and settles version conflicts.
///
/// The rule that makes this auditable: both payloads are written to disk before
/// any decision is taken, and the decision itself is stored. A conflict that was
/// "resolved" with no record of what it overwrote is indistinguishable from data
/// loss.
class ConflictResolver {
  ConflictResolver(this._db, {Map<String, ConflictPolicy>? policies})
    : _policies = policies ?? defaultPolicies;

  /// Per-entity policy. Financial documents default to `manual` on purpose.
  static const Map<String, ConflictPolicy> defaultPolicies = {
    'journal_entry': ConflictPolicy.manual,
    'invoice': ConflictPolicy.manual,
    'payment': ConflictPolicy.manual,
    'tax_snapshot': ConflictPolicy.manual,
    'stock_ledger': ConflictPolicy.serverWins,
    'order': ConflictPolicy.fieldMerge,
    'cart_line': ConflictPolicy.fieldMerge,
    'customer': ConflictPolicy.fieldMerge,
    'product': ConflictPolicy.clientWins,
    'settings': ConflictPolicy.serverWins,
    'notification': ConflictPolicy.serverWins,
  };

  final CommonDatabase _db;
  final Map<String, ConflictPolicy> _policies;

  ConflictPolicy policyFor(String entityType) =>
      _policies[entityType] ?? ConflictPolicy.manual;

  /// Persists a conflict and returns the settled payload when the policy allows
  /// an automatic decision. Returns null when the item needs a human.
  Map<String, dynamic>? record({
    required String operationId,
    required String entityType,
    required String entityId,
    required Map<String, dynamic> clientPayload,
    required Map<String, dynamic> serverPayload,
    DateTime? now,
    ConflictPolicy? policyOverride,
  }) {
    final policy = policyOverride ?? policyFor(entityType);
    final stamp = (now ?? DateTime.now()).toUtc().millisecondsSinceEpoch;
    final id = 'cf_${_randomHex(12)}';
    final merged = switch (policy) {
      ConflictPolicy.serverWins => serverPayload,
      ConflictPolicy.clientWins => clientPayload,
      ConflictPolicy.fieldMerge => mergeFields(
        client: clientPayload,
        server: serverPayload,
      ),
      ConflictPolicy.manual => null,
    };

    _db.execute(
      '''INSERT INTO lf_conflicts(
           id, operation_id, entity_type, entity_id, policy,
           client_payload_json, server_payload_json, merged_payload_json,
           resolved_at_ms, created_at_ms)
         VALUES(?,?,?,?,?,?,?,?,?,?)''',
      [
        id,
        operationId,
        entityType,
        entityId,
        conflictPolicyName(policy),
        jsonEncode(clientPayload),
        jsonEncode(serverPayload),
        merged == null ? null : jsonEncode(merged),
        merged == null ? null : stamp,
        stamp,
      ],
    );
    return merged;
  }

  /// A person picked a side. Recorded with a timestamp so the decision is
  /// attributable, not implied.
  void resolveManually(
    String conflictId, {
    required Map<String, dynamic> chosenPayload,
    DateTime? now,
  }) {
    final stamp = (now ?? DateTime.now()).toUtc().millisecondsSinceEpoch;
    _db.execute(
      '''UPDATE lf_conflicts SET merged_payload_json=?, resolved_at_ms=?
         WHERE id=? AND resolved_at_ms IS NULL''',
      [jsonEncode(chosenPayload), stamp, conflictId],
    );
  }

  List<ConflictRecord> pending({int limit = 100}) => _db
      .select(
        '''SELECT * FROM lf_conflicts WHERE resolved_at_ms IS NULL
           ORDER BY created_at_ms ASC LIMIT ?''',
        [limit],
      )
      .map(ConflictRecord.fromRow)
      .toList(growable: false);

  List<ConflictRecord> history({int limit = 100}) => _db
      .select(
        'SELECT * FROM lf_conflicts ORDER BY created_at_ms DESC LIMIT ?',
        [limit],
      )
      .map(ConflictRecord.fromRow)
      .toList(growable: false);

  int pendingCount() {
    final rows = _db.select(
      'SELECT COUNT(*) AS n FROM lf_conflicts WHERE resolved_at_ms IS NULL',
    );
    return (rows.first['n']! as num).toInt();
  }

  /// Field-level merge with an explicit rule, not a generic deep merge:
  ///
  ///  * fields only the client changed are taken from the client;
  ///  * fields only the server changed are taken from the server;
  ///  * fields both changed keep the server value unless the value is null on
  ///    the server, because a null from the server is usually a redaction, and
  ///    resurrecting a redacted value locally would be a leak.
  ///  * `id` never comes from the client.
  static Map<String, dynamic> mergeFields({
    required Map<String, dynamic> client,
    required Map<String, dynamic> server,
    Map<String, dynamic>? base,
  }) {
    final merged = <String, dynamic>{...server};
    final keys = <String>{...client.keys, ...server.keys};
    for (final key in keys) {
      if (key == 'id') continue;
      final inClient = client.containsKey(key);
      final inServer = server.containsKey(key);
      if (inClient && !inServer) {
        merged[key] = client[key];
        continue;
      }
      if (!inClient) continue;
      final unchangedOnServer = base != null && server[key] == base[key];
      final unchangedOnClient = base != null && client[key] == base[key];
      if (unchangedOnServer) {
        merged[key] = client[key];
      } else if (unchangedOnClient) {
        merged[key] = server[key];
      }
    }
    return merged;
  }

  static String _randomHex(int bytes) {
    final random = Random.secure();
    return List<int>.generate(bytes, (_) => random.nextInt(256))
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
  }
}
