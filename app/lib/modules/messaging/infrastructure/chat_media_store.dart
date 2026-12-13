import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import '../../../core/database/local_entity_store.dart';

/// فصل التخزين: الوسائط (صور/ملفات) تُحفظ في ملفات جهاز المستخدم
/// (دليل التطبيق) بينما القاعدة تحفظ المرجع فقط (بصمة + مسار + نوع)،
/// حتى لا تتضخم قاعدة البيانات مع الوقت.
class ChatMediaStore {
  ChatMediaStore(this.store, {String? baseDir}) {
    _baseDir = baseDir;
  }
  final LocalEntityStore store;
  String? _baseDir;

  Future<Directory> _dir() async {
    final root = _baseDir ?? (await getApplicationDocumentsDirectory()).path;
    final dir = Directory('$root/chat-media');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  /// يحفظ البايتات كملف على الجهاز ويسجل مرجعاً فقط في القاعدة.
  Future<Map<String, dynamic>> putMedia(
    Uint8List bytes, {
    required String roomId,
    String mime = 'application/octet-stream',
    String ext = 'bin',
  }) async {
    if (bytes.isEmpty) throw StateError('media_empty');
    final sha = _shaHex(bytes);
    final existing = store.get('message_media', sha);
    if (existing != null) return existing; // إلغاء التكرار بالبصمة
    final dir = await _dir();
    final file = File('${dir.path}/$sha.$ext');
    if (!file.existsSync()) file.writeAsBytesSync(bytes, flush: true);
    final row = {
      'id': sha,
      'room_id': roomId,
      'mime': mime,
      'ext': ext,
      'path': file.path,
      'size': bytes.length,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    };
    store.put(type: 'message_media', id: sha, payload: row);
    return row;
  }

  /// يقرأ الوسائط من الجهاز عبر مرجع القاعدة.
  Future<Uint8List?> readMedia(String mediaId) async {
    final row = store.get('message_media', mediaId);
    if (row == null) return null;
    final file = File('${row['path']}');
    return file.existsSync() ? file.readAsBytesSync() : null;
  }

  /// تفريغ الدردشة: يحذف رسائل الغرفة ووسائطها من الجهاز،
  /// ويبقي سجل التدقيق (chat_audit) سليماً.
  ({int messages, int media}) clearRoom(String roomId) {
    var messages = 0, media = 0;
    // الحذف يتم بمفتاح القاعدة الفعلي (entity_id) لأن المعرّف داخل
    // الحمولة قد يختلف عن المفتاح المخزَّن (معرّف مُنطَّق بنطاق الشركة).
    final textRows = store.database
        .entityRecords('message_text')
        .where((row) => row['deleted'] != 1)
        .toList();
    for (final row in textRows) {
      final payload =
          _payload(row['payload_json'] as String);
      if (payload['room_id'] == roomId || payload['room'] == roomId) {
        store.database.deleteEntity('message_text', '${row['entity_id']}');
        messages++;
      }
    }
    final mediaRows = store.database
        .entityRecords('message_media')
        .where((row) => row['deleted'] != 1)
        .toList();
    for (final row in mediaRows) {
      final payload = _payload(row['payload_json'] as String);
      if (payload['room_id'] == roomId) {
        final f = File('${payload['path']}');
        if (f.existsSync()) f.deleteSync();
        store.database.deleteEntity('message_media', '${row['entity_id']}');
        media++;
      }
    }
    return (messages: messages, media: media);
  }

  static Map<String, dynamic> _payload(String json) =>
      (const JsonCodec().decode(json) as Map).cast<String, dynamic>();

  String _shaHex(Uint8List bytes) {
    // بصمة FNV-1a بـ 32-بت (آمنة لـ dart2js: كل القيم ضمن نطاق JS number)
    // كافية لتفادي التكرار محلياً — ليست تجزئة أمنية.
    var h = 0x811c9dc5;
    for (final b in bytes) {
      h ^= b;
      h = (h * 0x01000193) & 0xFFFFFFFF;
    }
    return h.toRadixString(16).padLeft(8, '0');
  }
}
