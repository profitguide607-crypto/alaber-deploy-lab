import 'dart:convert';
import 'dart:typed_data';

import '../database/local_database.dart';
import 'private_media_crypto.dart';
import 'private_media_ledger.dart';

/// INACTIVE CANDIDATE. No provider/widget/upload/chat binding or key creation.
/// Approval of the architecture is NOT activation approval for these bytes.
class PrivateMediaReview {
  PrivateMediaReview._(
    this._owner,
    this._object,
    this._command,
    this._head,
    this._expires,
    this.operation,
  );
  final Object _owner;
  final String _object, _command, _head;
  final DateTime _expires;
  final String operation;
}

class PrivateMediaContent {
  PrivateMediaContent(this.bytes, this.metadata);
  final Uint8List bytes;
  final Map<String, dynamic> metadata;
}

class PrivateMediaVault {
  PrivateMediaVault({
    required this.database,
    required this.scope,
    required this.keys,
    required this.isCurrent,
  });
  final LocalDatabase database;
  final PrivateMediaScope scope;
  final PrivateMediaKeySource keys;
  final bool Function() isCurrent;
  final _cipher = PrivateMediaCipher();
  final _instance = Object();
  final _consumed = <String>{};
  void _ensure() {
    if (database.isClosed ||
        database.isMaintenanceActive ||
        database.requiresRestoreReview ||
        !isCurrent()) {
      privateMediaConflict();
    }
  }

  Future<Uint8List> _key() async {
    _ensure();
    final bytes = await keys.load(scope);
    try {
      _ensure();
      if (bytes.length != 32) privateMediaConflict();
      return Uint8List.fromList(bytes);
    } finally {
      bytes.fillRange(0, bytes.length, 0);
    }
  }

  Future<PrivateMediaReview> prepare(
    Uint8List bytes, {
    required String fileName,
    required String mime,
    required String purpose,
  }) {
    _ensure();
    if (bytes.isEmpty ||
        bytes.length > privateMediaMaxBytes ||
        utf8.encode(fileName).length > 512 ||
        fileName.isEmpty ||
        fileName.trim() != fileName ||
        RegExp(r'[\x00-\x1f\x7f/\\]').hasMatch(fileName) ||
        mime.length > 120 ||
        !RegExp(r'^[a-z0-9.+-]+/[a-z0-9.+-]+$').hasMatch(mime) ||
        !{'logo', 'image', 'file'}.contains(purpose)) {
      privateMediaConflict();
    }
    final input = Uint8List.fromList(bytes);
    final metadata = {
      'protocol': 'private-media-content-v1',
      'name': fileName,
      'mime': mime,
      'purpose': purpose,
      'length': input.length,
      'sha256': privateMediaBytesHash(input),
    };
    return database.guardDeferredWrites(() async {
      Uint8List? key, frame;
      try {
        key = await _key();
        final head = PrivateMediaLedger(database).head(scope.digest, key);
        final operation = privateMediaRandomId();
        final expires = DateTime.now().toUtc().add(const Duration(minutes: 2));
        final header = utf8.encode(jsonEncode(metadata));
        frame = Uint8List(4 + header.length + input.length);
        ByteData.sublistView(frame).setUint32(0, header.length);
        frame.setRange(4, 4 + header.length, header);
        frame.setRange(4 + header.length, frame.length, input);
        final aad = {
          'protocol': 'private-media-object-v1',
          'scope': scope.digest,
          'operation': operation,
          'previous': head,
        };
        final box = await _cipher.seal(key, frame, aad);
        _ensure();
        final object = {'aad': aad, 'box': box};
        final command = _cipher.authenticate(key, 'command', {
          'object': object,
          'expires': expires.toIso8601String(),
        });
        return PrivateMediaReview._(
          _instance,
          jsonEncode(object),
          command,
          head,
          expires,
          operation,
        );
      } finally {
        input.fillRange(0, input.length, 0);
        key?.fillRange(0, key.length, 0);
        frame?.fillRange(0, frame.length, 0);
      }
    }, isCurrent: isCurrent);
  }

  Future<Map<String, dynamic>> commit(
    PrivateMediaReview review, {
    required bool approved,
  }) {
    _ensure();
    if (!approved ||
        !identical(review._owner, _instance) ||
        _consumed.contains(review.operation) ||
        !review._expires.isAfter(DateTime.now().toUtc())) {
      privateMediaConflict();
    }
    _consumed.add(review.operation);
    return database.guardDeferredWrites(() async {
      final key = await _key();
      try {
        _ensure();
        if (!review._expires.isAfter(DateTime.now().toUtc())) {
          privateMediaConflict();
        }
        return PrivateMediaLedger(database).append(
          scope.digest,
          key,
          review.operation,
          review._command,
          review._head,
          Map<String, dynamic>.from(jsonDecode(review._object) as Map),
        );
      } finally {
        key.fillRange(0, key.length, 0);
      }
    }, isCurrent: isCurrent);
  }

  Future<PrivateMediaContent> read(String operation) {
    _ensure();
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(operation)) privateMediaConflict();
    return database.guardDeferredWrites(() async {
      final key = await _key();
      Uint8List? plain;
      try {
        final object = PrivateMediaLedger(database)
            .sealed(scope.digest, operation, key);
        if (object.length != 2 ||
            object['aad'] is! Map ||
            object['box'] is! Map) {
          privateMediaConflict();
        }
        final aad = Map<String, dynamic>.from(object['aad'] as Map);
        if (aad.length != 4 ||
            aad['protocol'] != 'private-media-object-v1' ||
            aad['scope'] != scope.digest ||
            aad['operation'] != operation) {
          privateMediaConflict();
        }
        plain = await _cipher.open(
          key,
          Map<String, dynamic>.from(object['box'] as Map),
          aad,
        );
        _ensure();
        if (plain.length < 5) privateMediaConflict();
        final size = ByteData.sublistView(plain).getUint32(0);
        if (size > 4096 || size + 4 >= plain.length) privateMediaConflict();
        final metadata = Map<String, dynamic>.from(
          jsonDecode(utf8.decode(plain.sublist(4, 4 + size))) as Map,
        );
        final bytes = Uint8List.fromList(plain.sublist(4 + size));
        if (metadata.length != 6 ||
            metadata['protocol'] != 'private-media-content-v1' ||
            bytes.length > privateMediaMaxBytes ||
            metadata['length'] != bytes.length ||
            metadata['sha256'] != privateMediaBytesHash(bytes)) {
          bytes.fillRange(0, bytes.length, 0);
          privateMediaConflict();
        }
        // Re-read authenticated local completion evidence after decrypt awaits.
        PrivateMediaLedger(database).sealed(scope.digest, operation, key);
        _ensure();
        return PrivateMediaContent(bytes, Map.unmodifiable(metadata));
      } finally {
        key.fillRange(0, key.length, 0);
        plain?.fillRange(0, plain.length, 0);
      }
    }, isCurrent: isCurrent);
  }
}
