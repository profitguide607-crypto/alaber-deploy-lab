import 'dart:convert';

import 'package:crypto/crypto.dart';

/// The bytes of supported embedded images are stored in the business rows.
/// This manifest verifies their exact digest, size and declared media type.
class CompanyArchiveMedia {
  static const format = 'alaber-company-envelope-v1';
  static const _maxImage = 4 * 1024 * 1024;
  static final _image = RegExp(
    r'^data:image/(png|jpeg|webp|gif);base64,([A-Za-z0-9+/=\r\n]+)$',
  );

  static Map<String, int> manifest(Map<String, dynamic> document) {
    final results = <String, int>{};
    void visit(Object? value, int depth) {
      if (depth > 50) throw const FormatException('company_media_depth');
      if (value is Map) {
        for (final item in value.values) {
          visit(item, depth + 1);
        }
      } else if (value is List) {
        for (final item in value) {
          visit(item, depth + 1);
        }
      } else if (value is String &&
          value.trimLeft().toLowerCase().startsWith('data:')) {
        final match = _image.firstMatch(value);
        if (match == null ||
            match.end != value.length ||
            match.group(2)!.length > _maxImage * 2) {
          throw const FormatException('company_media_unsupported');
        }
        final bytes = base64Decode(match.group(2)!);
        if (bytes.isEmpty || bytes.length > _maxImage) {
          throw const FormatException('company_media_size');
        }
        results['${match.group(1)}:${sha256.convert(bytes)}'] = bytes.length;
      }
    }

    final rows = document['rows'];
    if (rows is! List) throw const FormatException('company_media_rows');
    for (final row in rows) {
      if (row is! Map || row['payload_json'] is! String) {
        throw const FormatException('company_media_row');
      }
      visit(jsonDecode(row['payload_json'] as String), 0);
    }
    return results;
  }

  static Map<String, dynamic> unwrap(Map<String, dynamic> envelope) {
    if (envelope['format'] != format) {
      manifest(envelope); // Legacy documents still validate embedded bytes.
      return envelope;
    }
    final document = envelope['business'];
    final saved = envelope['media'];
    if (envelope.length != 3 ||
        document is! Map<String, dynamic> ||
        saved is! Map<String, dynamic>) {
      throw const FormatException('company_media_manifest');
    }
    final actual = manifest(document);
    if (actual.length != saved.length ||
        actual.entries.any(
          (e) => saved[e.key] is! int || saved[e.key] != e.value,
        )) {
      throw const FormatException('company_media_mismatch');
    }
    return document;
  }
}
