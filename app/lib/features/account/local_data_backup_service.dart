import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../../core/database/local_database.dart';

class LocalDataBackupService {
  const LocalDataBackupService();

  static const maxArchiveBytes = 100 * 1024 * 1024;
  static const _format = 'alaber-encrypted-backup';
  static const _version = 1;
  static const _memoryKiB = 19456;
  static const _iterations = 2;
  static const _parallelism = 1;
  static const _aad = 'AlABER local business backup v1';
  static final _argon = Argon2id(
    memory: _memoryKiB,
    iterations: _iterations,
    parallelism: _parallelism,
    hashLength: 32,
  );
  static final _cipher = AesGcm.with256bits();

  Future<Uint8List> encryptDatabase(
    LocalDatabase database,
    String password,
  ) async {
    return encryptBytes(
      Uint8List.fromList(
        utf8.encode(jsonEncode(database.createLocalBackupDocument())),
      ),
      password,
    );
  }

  Future<Uint8List> encryptBytes(Uint8List clearText, String password) async {
    _validatePassword(password);
    if (clearText.length > maxArchiveBytes) {
      throw const FormatException('حجم النسخة يتجاوز الحد المسموح');
    }
    final random = Random.secure();
    final salt = List<int>.generate(16, (_) => random.nextInt(256));
    final nonce = List<int>.generate(
      _cipher.nonceLength,
      (_) => random.nextInt(256),
    );
    final key = await _argon.deriveKeyFromPassword(
      password: password,
      nonce: salt,
    );
    final box = await _cipher.encrypt(
      clearText,
      secretKey: key,
      nonce: nonce,
      aad: utf8.encode(_aad),
    );
    final envelope = <String, Object>{
      'format': _format,
      'version': _version,
      'cipher': 'AES-256-GCM',
      'kdf': 'Argon2id',
      'memoryKiB': _memoryKiB,
      'iterations': _iterations,
      'parallelism': _parallelism,
      'salt': base64Encode(salt),
      'nonce': base64Encode(box.nonce),
      'cipherText': base64Encode(box.cipherText),
      'tag': base64Encode(box.mac.bytes),
    };
    final bytes = Uint8List.fromList(utf8.encode(jsonEncode(envelope)));
    if (bytes.length > maxArchiveBytes) {
      throw const FormatException('حجم ملف النسخة المشفرة يتجاوز الحد المسموح');
    }
    return bytes;
  }

  Future<Map<String, dynamic>> decryptDocument(
    List<int> encryptedBytes,
    String password,
  ) async {
    final document = jsonDecode(
      utf8.decode(await decryptBytes(encryptedBytes, password)),
    );
    if (document is! Map<String, dynamic>) {
      throw const FormatException('محتوى النسخة غير صالح');
    }
    return document;
  }

  Future<Uint8List> decryptBytes(
    List<int> encryptedBytes,
    String password,
  ) async {
    _validatePassword(password);
    if (encryptedBytes.isEmpty || encryptedBytes.length > maxArchiveBytes) {
      throw const FormatException('حجم ملف النسخة غير صالح');
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(encryptedBytes));
    } on FormatException {
      throw const FormatException('الملف ليس نسخة AlABER مشفرة صالحة');
    }
    if (decoded is! Map<String, dynamic> ||
        decoded['format'] != _format ||
        decoded['version'] != _version ||
        decoded['cipher'] != 'AES-256-GCM' ||
        decoded['kdf'] != 'Argon2id' ||
        decoded['memoryKiB'] != _memoryKiB ||
        decoded['iterations'] != _iterations ||
        decoded['parallelism'] != _parallelism) {
      throw const FormatException('تنسيق أو معلمات تشفير النسخة غير مدعومة');
    }
    final salt = _decodeBytes(decoded['salt'], expectedLength: 16);
    final nonce = _decodeBytes(
      decoded['nonce'],
      expectedLength: _cipher.nonceLength,
    );
    final tag = _decodeBytes(
      decoded['tag'],
      expectedLength: _cipher.macAlgorithm.macLength,
    );
    final cipherText = _decodeBytes(decoded['cipherText']);
    final key = await _argon.deriveKeyFromPassword(
      password: password,
      nonce: salt,
    );
    try {
      final clearText = await _cipher.decrypt(
        SecretBox(cipherText, nonce: nonce, mac: Mac(tag)),
        secretKey: key,
        aad: utf8.encode(_aad),
      );
      if (clearText.isEmpty || clearText.length > maxArchiveBytes) {
        throw const FormatException('حجم النسخة الداخلية غير صالح');
      }
      return Uint8List.fromList(clearText);
    } on SecretBoxAuthenticationError {
      throw const FormatException('كلمة المرور غير صحيحة أو الملف تم تعديله');
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException(
        'تعذر فك النسخة: تحقق من كلمة المرور وسلامة الملف',
      );
    }
  }

  List<int> _decodeBytes(Object? value, {int? expectedLength}) {
    if (value is! String || value.length > maxArchiveBytes * 2) {
      throw const FormatException('بيانات تشفير الملف غير صالحة');
    }
    final List<int> bytes;
    try {
      bytes = base64Decode(value);
    } on FormatException {
      throw const FormatException('ترميز بيانات التشفير غير صالح');
    }
    if ((expectedLength != null && bytes.length != expectedLength) ||
        (expectedLength == null && bytes.isEmpty)) {
      throw const FormatException('طول بيانات التشفير غير صالح');
    }
    return bytes;
  }

  void _validatePassword(String password) {
    if (password.length < 12 || password.length > 256) {
      throw const FormatException('استخدم كلمة مرور من 12 إلى 256 حرفًا');
    }
  }
}
