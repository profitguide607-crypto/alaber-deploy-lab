import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Deterministic JSON used for request hashes and checksums.
///
/// Two payloads that differ only in key order must produce the same hash,
/// otherwise the outbox would treat an idempotent retry as a new request and
/// the server would apply it twice.
String canonicalJson(Object? value) => jsonEncode(_normalize(value));

Object? _normalize(Object? value) {
  if (value is Map) {
    final keys = value.keys.map((k) => k.toString()).toList()..sort();
    return <String, Object?>{for (final k in keys) k: _normalize(value[k])};
  }
  if (value is Iterable) return value.map(_normalize).toList(growable: false);
  if (value is DateTime) return value.toUtc().toIso8601String();
  return value;
}

/// SHA-256 of the canonical form, hex encoded.
String requestHashOf(Object? payload) =>
    sha256.convert(utf8.encode(canonicalJson(payload))).toString();

/// SHA-256 over an ordered list of SQL statements, used to detect a migration
/// that was edited after it had already been applied.
String statementsChecksum(List<String> statements) => sha256
    .convert(utf8.encode(statements.map((s) => s.trim()).join('\n---\n')))
    .toString();
