import 'dart:convert';

import 'local_database.dart';
import 'local_entity_store.dart';

/// Persist proof and intent transition together. Never delete an uncertain request.
void persistCommandDecision(
  LocalEntityStore store, {
  required String type,
  required Map<String, dynamic> intent,
  required Map<String, dynamic> decision,
}) {
  final key = intent['id'] as String;
  store.database.transaction(() {
    final original = store.get(type, key);
    if (original == null ||
        original['status'] != 'awaiting_ack' ||
        jsonEncode(original) != jsonEncode(intent)) {
      throw StateError('command_intent_changed_during_review');
    }
    void put(String entity, String id, Map<String, dynamic> row) {
      if (store.database.hasOutstandingSyncOperation(entity, id)) {
        throw StateError('command_evidence_dirty_row');
      }
      store.put(type: entity, id: id, payload: row);
      if (store.database.entityRecord(entity, id)?['payload_json'] !=
          jsonEncode(row)) {
        throw StateError('command_evidence_not_persisted');
      }
    }

    final proofId = '$type:$key';
    if (store.get('command_decision_evidence', proofId) != null) {
      throw StateError('command_evidence_already_recorded');
    }
    put('command_decision_evidence', proofId, {
      'id': proofId,
      'company_id': intent['company_id'],
      'actor_id': intent['actor_id'],
      'intent_id': key,
      'intent_type': type,
      'decision': decision,
      'recorded_at': DateTime.now().toUtc().toIso8601String(),
    });
    put(type, key, {
      ...intent,
      'status': decision['outcome'] == 'rejected' ? 'rejected' : 'acknowledged',
      'result': decision['result'],
      'terminal_decision': decision,
    });
  });
}

/// A delayed ordinary response may not overwrite proof saved by another review.
void persistCommandAcknowledgement(
  LocalEntityStore store, {
  required String type,
  required Map<String, dynamic> intent,
  required Map<String, dynamic> result,
  int? confirmedRevision,
}) {
  final key = intent['id'] as String;
  store.database.transaction(() {
    final current = store.get(type, key);
    if (current?['status'] == 'acknowledged' &&
        jsonEncode(current?['request']) == jsonEncode(intent['request']) &&
        jsonEncode(current?['result']) == jsonEncode(result)) {
      return;
    }
    if (current == null ||
        current['status'] != 'awaiting_ack' ||
        jsonEncode(current) != jsonEncode(intent)) {
      throw StateError('command_ack_conflicts_with_terminal_decision');
    }
    if (store.database.hasOutstandingSyncOperation(type, key)) {
      throw StateError('command_evidence_dirty_row');
    }
    final row = {...intent, 'status': 'acknowledged', 'result': result};
    if (confirmedRevision != null) {
      row['confirmed_revision'] = confirmedRevision;
    }
    store.put(type: type, id: key, payload: row);
    if (store.database.entityRecord(type, key)?['payload_json'] !=
        jsonEncode(row)) {
      throw StateError('command_evidence_not_persisted');
    }
  });
}
