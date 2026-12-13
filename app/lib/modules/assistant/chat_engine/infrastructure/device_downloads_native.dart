import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

class ChatDeviceDownloads {
  static const channel = MethodChannel('alaber/chat_downloads');
  static Future<String> save(Uint8List bytes, String name, String mime) async {
    final safe = name.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    if (Platform.isAndroid) {
      return await channel.invokeMethod<String>('save', {
            'bytes': bytes,
            'name': safe,
            'mime': mime,
          }) ??
          'اختيار المستخدم';
    }
    final root = await getDownloadsDirectory();
    if (root == null) throw StateError('Downloads unavailable');
    final dir = Directory('${root.path}/AlABER');
    await dir.create(recursive: true);
    final file = File(
      '${dir.path}/${DateTime.now().microsecondsSinceEpoch}-$safe',
    );
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  static Future<int> clear() async {
    if (Platform.isAndroid) {
      return await channel.invokeMethod<int>('clear') ?? 0;
    }
    final root = await getDownloadsDirectory();
    if (root == null) return 0;
    final dir = Directory('${root.path}/AlABER');
    if (!dir.existsSync()) return 0;
    var count = 0;
    // Only app-named copies, never arbitrary user downloads or cloud/server records.
    for (final file in dir.listSync().whereType<File>()) {
      if (RegExp(r'^\d{16,}-').hasMatch(file.uri.pathSegments.last)) {
        await file.delete();
        count++;
      }
    }
    return count;
  }
}
