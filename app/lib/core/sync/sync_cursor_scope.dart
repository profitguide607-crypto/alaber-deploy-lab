import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Do not reuse a former account/company/authority cursor: it can skip older
/// authorized events after a scope switch. Legacy metadata is preserved, not
/// copied, deleted or treated as proof of acceptance of a new authority.
String scopedSyncCursorKey({
  required String authority,
  required String actor,
  required String company,
}) =>
    'sync_cursor.v2.${sha256.convert(utf8.encode(jsonEncode([authority, actor, company])))}';
