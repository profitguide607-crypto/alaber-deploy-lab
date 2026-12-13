import 'package:flutter/material.dart';

import '../application/chat_engine_controller.dart';

Future<void> manageChatGroup(
  BuildContext context,
  ChatEngineController engine,
) async {
  final rows = List<Map<String, dynamic>>.from(
    (await engine.transport.engine('${engine.path}/members') as List).map(
      (v) => Map<String, dynamic>.from(v as Map),
    ),
  );
  if (!context.mounted || !engine.live) return;
  final choice = await showDialog<Map<String, dynamic>>(
    context: context,
    builder: (c) => SimpleDialog(
      title: const Text('إدارة أعضاء المجموعة'),
      children: [
        SimpleDialogOption(
          onPressed: () => Navigator.pop(c, {'action': 'invite'}),
          child: const Text('دعوة عضو جديد'),
        ),
        for (final row in rows)
          ListTile(
            title: Text('${row['name'] ?? 'عضو'}'),
            subtitle: Text(
              row['role'] == 'owner'
                  ? 'مالك المجموعة'
                  : row['state'] == 'invited'
                  ? 'دعوة بانتظار القبول'
                  : row['role'] == 'moderator'
                  ? 'مشرف المجموعة'
                  : 'عضو',
            ),
            trailing: row['role'] == 'owner'
                ? null
                : PopupMenuButton<String>(
                    tooltip: 'إجراءات العضو',
                    onSelected: (action) =>
                        Navigator.pop(c, {'action': action, 'user': row['id']}),
                    itemBuilder: (_) => [
                      if (row['state'] == 'active' &&
                          row['role'] != 'moderator')
                        const PopupMenuItem(
                          value: 'moderator',
                          child: Text('تعيين مشرف'),
                        ),
                      const PopupMenuItem(
                        value: 'remove',
                        child: Text('إزالة من المجموعة'),
                      ),
                    ],
                  ),
          ),
      ],
    ),
  );
  if (choice == null || !context.mounted || !engine.live) return;
  if (choice['action'] == 'invite') {
    final people = await engine.repo.candidates();
    if (!context.mounted || !engine.live) return;
    final existing = rows.map((r) => r['id']).toSet();
    final target = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(
        title: const Text('دعوة عضو للمجموعة'),
        children: [
          for (final p in people.where((p) => !existing.contains(p.id)))
            SimpleDialogOption(
              onPressed: () => Navigator.pop(c, p.id),
              child: Text(p.name),
            ),
        ],
      ),
    );
    if (target == null) return;
    choice['user'] = target;
  } else {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('تأكيد تغيير العضوية'),
        content: Text(
          choice['action'] == 'remove'
              ? 'سيفقد العضو الوصول إلى المجموعة. الرسائل السابقة تبقى محفوظة دون حذف.'
              : 'سيحصل العضو على صلاحيات إدارة العضوية داخل المجموعة.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('تأكيد'),
          ),
        ],
      ),
    );
    if (ok != true) return;
  }
  if (!engine.live) return;
  await engine.transport.engine(
    '${engine.path}/group',
    method: 'POST',
    data: choice,
  );
}
