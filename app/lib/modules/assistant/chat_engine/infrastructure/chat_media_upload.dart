import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:file_selector/file_selector.dart';
import 'package:image/image.dart' as image;

import '../domain/chat_engine_contract.dart';

class ChatMediaUpload {
  static Future<Map<String, String>?> pickAndUpload(
    ChatEngineTransport transport,
    String room,
    bool Function() current,
  ) async {
    final file = await openFile(
      acceptedTypeGroups: [
        const XTypeGroup(
          label: 'وسائط',
          extensions: ['jpg', 'jpeg', 'png', 'webp', 'pdf', 'mp4', 'webm'],
        ),
      ],
    );
    if (file == null || !current()) return null;
    return uploadFile(transport, room, current, file);
  }

  static Future<Map<String, String>?> uploadFile(
    ChatEngineTransport transport,
    String room,
    bool Function() current,
    XFile file, {
    bool voice = false,
  }) async {
    final ext = file.name.toLowerCase().split('.').last;
    final photo = ['jpg', 'jpeg', 'png', 'webp'].contains(ext),
        limit = photo ? 4194304 : 26214400;
    if (await file.length() > limit) throw StateError('chat_file_too_large');
    Uint8List bytes = await file.readAsBytes();
    String mime = voice
            ? (file.name.endsWith('.wav') ? 'audio/wav' : 'audio/webm')
            : ['mp4', 'webm'].contains(ext)
            ? 'video/$ext'
            : 'application/pdf',
        type = voice
            ? 'voice'
            : ['mp4', 'webm'].contains(ext)
            ? 'video'
            : 'file';
    if (photo) {
      final decoder = image.findDecoderForData(bytes),
          info = decoder?.startDecode(bytes);
      if (info == null ||
          info.width < 1 ||
          info.height < 1 ||
          info.width * info.height > 16000000) {
        throw StateError('chat_image_dimensions');
      }
      final decoded = decoder!.decodeFrame(0);
      if (decoded == null) throw StateError('chat_image_decode');
      final resized = decoded.width > 1600 || decoded.height > 1600
          ? image.copyResize(
              decoded,
              width: decoded.width >= decoded.height ? 1600 : null,
              height: decoded.height > decoded.width ? 1600 : null,
            )
          : decoded;
      bytes = Uint8List.fromList(image.encodeJpg(resized, quality: 82));
      mime = 'image/jpeg';
      type = 'image';
    }
    if (!current()) return null;
    final path = Uri.encodeComponent(room),
        checksum = sha256.convert(bytes).toString();
    final upload = Map<String, dynamic>.from(
      await transport.engine(
        '$path/uploads',
        method: 'POST',
        data: {'mime': mime, 'size': bytes.length, 'sha256': checksum},
      ) as Map,
    );
    if (!current()) return null;
    if (transport is! ChatBinaryTransport || upload['provider'] != 'local') {
      throw StateError('local_storage_required');
    }
    await (transport as ChatBinaryTransport).engineUpload(
      '${upload['upload_path']}',
      bytes,
    );
    bytes = Uint8List(0);
    if (!current()) return null;
    await transport.engine(
      '$path/uploads/${Uri.encodeComponent('${upload['id']}')}/commit',
      method: 'POST',
    );
    if (!current()) return null;
    return {
      'media_id': '${upload['id']}',
      'type': type,
      'name': file.name,
      'mime': mime,
    };
  }
}
