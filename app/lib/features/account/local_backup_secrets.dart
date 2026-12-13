import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../../core/session/session_storage.dart';

/// Same-device encrypted-backup secrets only. Never in SQLite, export envelopes,
/// logs or UI. Losing secure storage does not make encrypted archives readable.
class LocalBackupSecrets {
  const LocalBackupSecrets(this.storage);
  final LocalCredentialStorage storage;
  static String generate() => base64UrlEncode(
    List<int>.generate(32, (_) => Random.secure().nextInt(256)),
  );
  String _key(String owner, String device, List<int> file) =>
      'backup-secret-v1:${sha256.convert(utf8.encode(jsonEncode([owner, device, sha256.convert(file).toString()])))}';

  Future<void> remember(
    String owner,
    String device,
    List<int> file,
    String secret, {
    required void Function() assertCurrent,
  }) async {
    assertCurrent();
    final key = _key(owner, device, file);
    await storage.writeLocalCredential(key, secret);
    assertCurrent();
    if (await storage.readLocalCredential(key) != secret) {
      throw StateError('backup_secret_not_saved');
    }
    assertCurrent();
  }

  Future<String?> recall(
    String owner,
    String device,
    List<int> file, {
    required void Function() assertCurrent,
  }) async {
    assertCurrent();
    final secret = await storage.readLocalCredential(_key(owner, device, file));
    assertCurrent();
    return secret;
  }
}
