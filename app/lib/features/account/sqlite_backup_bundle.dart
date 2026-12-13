import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:cryptography/cryptography.dart';

import '../../core/database/local_database.dart';
import 'sqlite_backup_zip.dart';

const backupBundleMaxBytes = 70 * 1024 * 1024;
const backupMaxImageBytes = 4 * 1024 * 1024;
Future<String> backupDigest(List<int> bytes) async =>
    (await Sha256().hash(bytes)).bytes
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();

class SqliteBackupBundle {
  const SqliteBackupBundle(this.sqlite, this.manifest);
  final Uint8List sqlite;
  final Map<String, dynamic> manifest;
  bool get mediaComplete => manifest['externalMediaCount'] == 0;
  int get imageCount => (manifest['images'] as List).length;

  static Future<Uint8List> encode(
    LocalDatabase db,
    Uint8List sqlite, {
    required String deviceId,
  }) async {
    final archive = Archive();
    final data = db.sqliteSnapshotMediaReferences(sqlite);
    final images = <Map<String, Object>>[];
    final seen = <String>{};
    var total = sqlite.length;
    for (final ref in data['embedded']!) {
      final match = RegExp(
        r'^data:image/(png|jpeg|webp|gif);base64,([A-Za-z0-9+/=\r\n]+)$',
      ).firstMatch(ref);
      if (match == null) {
        throw const FormatException('صيغة صورة محلية غير مدعومة');
      }
      final bytes = base64Decode(match.group(2)!);
      if (bytes.isEmpty || bytes.length > backupMaxImageBytes) {
        throw const FormatException('حجم صورة النسخة غير صالح');
      }
      final digest = await backupDigest(bytes);
      if (!seen.add(digest)) continue;
      total += bytes.length;
      if (total > backupBundleMaxBytes) {
        throw const FormatException('الصور تتجاوز حجم النسخة الآمن');
      }
      final name = 'images/$digest.${match.group(1)}';
      images.add({'name': name, 'sha256': digest, 'bytes': bytes.length});
      archive.addFile(ArchiveFile.bytes(name, bytes));
    }
    final manifest = <String, Object>{
      'format': 'alaber-sqlite-media-backup',
      'version': 1,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'localSchemaVersion': db.localSchemaVersion,
      'sourceDeviceHash': await backupDigest(utf8.encode(deviceId)),
      'database': {
        'name': 'business.sqlite',
        'bytes': sqlite.length,
        'sha256': await backupDigest(sqlite),
      },
      'images': images,
      'externalMediaCount': data['external']!.length,
      'syncReplayRequiresReview': true,
    };
    archive.addFile(ArchiveFile.bytes('business.sqlite', sqlite));
    archive.addFile(ArchiveFile.string('manifest.json', jsonEncode(manifest)));
    for (final file in archive) {
      file.compression = CompressionType.none;
    }
    final encoded = ZipEncoder().encode(archive);
    if (encoded.length > backupBundleMaxBytes) {
      throw const FormatException('حجم حزمة النسخة يتجاوز الحد الآمن');
    }
    return Uint8List.fromList(encoded);
  }

  static Future<SqliteBackupBundle> decode(Uint8List bytes) async {
    if (bytes.isEmpty || bytes.length > backupBundleMaxBytes) {
      throw const FormatException('حجم حزمة النسخة غير صالح');
    }
    final entries = decodeStoredBackupZip(
      bytes,
      maxBytes: backupBundleMaxBytes,
      databaseLimit: sqliteBackupMaxBytes,
      imageLimit: backupMaxImageBytes,
    );
    final manifestFile = entries['manifest.json'];
    final databaseFile = entries['business.sqlite'];
    if (manifestFile == null || databaseFile == null) {
      throw const FormatException('النسخة ناقصة');
    }
    final decoded = jsonDecode(utf8.decode(manifestFile.content));
    if (decoded is! Map<String, dynamic> ||
        decoded['format'] != 'alaber-sqlite-media-backup' ||
        decoded['version'] != 1 ||
        DateTime.tryParse('${decoded['createdAt']}') == null ||
        decoded['localSchemaVersion'] is! int ||
        decoded['database'] is! Map ||
        decoded['images'] is! List ||
        decoded['externalMediaCount'] is! int ||
        (decoded['externalMediaCount'] as int) < 0 ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch('${decoded['sourceDeviceHash']}')) {
      throw const FormatException('بيان النسخة غير صالح');
    }
    final wanted = decoded['database'] as Map;
    final sqlite = Uint8List.fromList(databaseFile.content);
    if (wanted['name'] != 'business.sqlite' ||
        wanted['bytes'] != sqlite.length ||
        wanted['sha256'] != await backupDigest(sqlite)) {
      throw const FormatException('فشل التحقق من بصمة SQLite');
    }
    final names = <String>{'business.sqlite', 'manifest.json'};
    for (final row in decoded['images'] as List) {
      if (row is! Map ||
          row['name'] is! String ||
          !names.add(row['name'] as String)) {
        throw const FormatException('بيان الصور غير صالح');
      }
      final file = entries[row['name']];
      if (file == null ||
          row['bytes'] != file.size ||
          row['sha256'] != await backupDigest(file.content)) {
        throw const FormatException('ملف صورة ناقص أو غير مطابق');
      }
    }
    if (names.length != entries.length) {
      throw const FormatException('النسخة تتضمن ملفات غير مسجلة');
    }
    return SqliteBackupBundle(sqlite, decoded);
  }

  Future<void> verifyMedia(LocalDatabase db) async {
    final refs = db.sqliteSnapshotMediaReferences(sqlite);
    final hashes = <String>{};
    for (final ref in refs['embedded']!) {
      final comma = ref.indexOf(',');
      if (comma < 0) throw const FormatException('مرجع صورة غير صالح');
      hashes.add(await backupDigest(base64Decode(ref.substring(comma + 1))));
    }
    final saved = (manifest['images'] as List)
        .map((r) => (r as Map)['sha256'])
        .toSet();
    if (hashes.length != saved.length ||
        !hashes.containsAll(saved) ||
        refs['external']!.length != manifest['externalMediaCount']) {
      throw const FormatException('الصور لا تطابق قاعدة النسخة');
    }
  }
}
