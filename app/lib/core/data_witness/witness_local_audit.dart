import 'witness_codec.dart';

// Audit is NOT merely the envelope MAC: it is an ordered retained commitment
// log. No payload, media, business history or keys. Never silently compacted.
const witnessAuditLimit = 512;
void validateWitnessAudit(dynamic raw) {
  if (raw is! List || raw.isEmpty || raw.length > witnessAuditLimit) {
    witnessFail();
  }
  var previous = witnessZero;
  for (final entry in raw) {
    if (entry is! Map<String, dynamic>) witnessFail();
    final body = witnessCopy(entry), digest = body.remove('digest');
    if (body.length != 5 ||
        body['protocol'] != 'data-witness-local-audit-v1' ||
        !['stage', 'finalize', 'retire'].contains(body['action']) ||
        body['operation'] is! String ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(body['operation'] as String) ||
        body['at'] is! int ||
        body['previous'] != previous ||
        digest != witnessDigest(body)) {
      witnessFail();
    }
    previous = digest as String;
  }
}

List<dynamic> appendWitnessAudit(dynamic old, String action, String operation) {
  final entries = old == null ? <dynamic>[] : List<dynamic>.from(old as List);
  if (entries.isNotEmpty) validateWitnessAudit(entries);
  // Reserve final audit capacity BEFORE making the remote commitment.
  if (entries.length >= witnessAuditLimit ||
      (action == 'stage' && entries.length >= witnessAuditLimit - 1)) {
    witnessFail();
  }
  final event = {
    'protocol': 'data-witness-local-audit-v1',
    'action': action,
    'operation': operation,
    'at': DateTime.now().millisecondsSinceEpoch,
    'previous': entries.isEmpty ? witnessZero : entries.last['digest'],
  };
  final next = [
    ...entries,
    {...event, 'digest': witnessDigest(event)},
  ];
  validateWitnessAudit(next);
  return next;
}
