import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/database/local_database.dart';
import '../../../core/database/local_entity_store.dart';
import '../infrastructure/chat_media_store.dart';
import 'package:app/core/widgets/status_snack.dart';

/// أدوات بيانات الدردشة: تفريغ الغرفة (رسائل + وسائط من الجهاز) وتصدير
/// نسخة نصية للمشاركة. سجل التدقيق (chat_audit) لا يُمس أبداً.
abstract final class ChatDataActions {
  static Future<void> showSheet(
    BuildContext context, {
    required LocalDatabase database,
    required String roomId,
    required String roomTitle,
    required List<({String senderName, String body, String createdAt})>
        messages,
  }) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.ios_share),
              title: const Text('تصدير المحادثة (ملف نصي)'),
              onTap: () => Navigator.pop(ctx, 'export'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_sweep_outlined),
              title: const Text('تفريغ هذه الدردشة'),
              subtitle: const Text(
                'تُحذف الرسائل ووسائطها من هذا الجهاز. يبقى سجل التدقيق محفوظاً.',
              ),
              onTap: () => Navigator.pop(ctx, 'clear'),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !context.mounted) return;
    if (choice == 'export') {
      await _export(context, roomTitle, messages);
    } else if (choice == 'clear') {
      await _clear(context, database, roomId);
    }
  }

  static Future<void> _export(
    BuildContext context,
    String title,
    List<({String senderName, String body, String createdAt})> messages,
  ) async {
    final buf = StringBuffer('$title\n${'-' * 40}\n');
    for (final m in messages) {
      buf.writeln('${m.createdAt} | ${m.senderName}: ${m.body}');
    }
    final dir = await getApplicationDocumentsDirectory();
    final safe = title.replaceAll(RegExp(r'[^\w\u0600-\u06FF-]'), '_');
    final file = File(
      '${dir.path}/chat-$safe-${DateTime.now().millisecondsSinceEpoch}.txt',
    );
    file.writeAsStringSync(buf.toString(), flush: true);
    await SharePlus.instance.share(
      ShareParams(files: [XFile(file.path)], text: title),
    );
  }

  static Future<void> _clear(
    BuildContext context,
    LocalDatabase database,
    String roomId,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تفريغ الدردشة؟'),
        content: const Text(
          'سيُحذف هذا الإجراء الرسائل والوسائط من هذا الجهاز نهائياً. '
          'لا يمكن التراجع. متابعة؟',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('تفريغ'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final result = ChatMediaStore(LocalEntityStore(database)).clearRoom(roomId);
    if (context.mounted) {
      showAutoSnack(context, 'فُرّغت الدردشة: ${result.messages} رسالة و${result.media} وسائط.',);
    }
  }
}
