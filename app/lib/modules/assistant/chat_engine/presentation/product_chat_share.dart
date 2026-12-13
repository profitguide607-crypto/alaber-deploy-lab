import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../messaging/infrastructure/messaging_provider.dart';
import '../../../messaging/presentation/conversation_view.dart';
import '../domain/chat_engine_contract.dart';
import 'package:app/core/widgets/status_snack.dart';

class ProductChatShare extends ConsumerWidget {
  const ProductChatShare({required this.product, super.key});
  final Map<String, dynamic> product;
  @override
  Widget build(BuildContext context, WidgetRef ref) => IconButton(
    icon: const Icon(Icons.chat_bubble_outline),
    tooltip: 'استفسار ومشاركة داخل الدردشة',
    onPressed: () async {
      final repo = await ref.read(messagingProvider.future);
      if (!context.mounted) return;
      if (repo == null || !repo.valid || repo is! ChatEngineTransport) {
        showAutoSnack(context, 'سجّل دخولًا موثقًا واختر الشركة لبدء المحادثة.');
        return;
      }
      final agents = await repo.agents();
      if (!context.mounted || !repo.valid) return;
      final target = await showDialog<String>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('إرسال استفسار عن المنتج'),
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('اختر جهة خدمة منشورة. لن يُرسل شيء قبل التأكيد.'),
            ),
            for (final person in agents.where((p) => p.id != repo.user))
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, person.id),
                child: Text(person.name),
              ),
            if (agents.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('لم تُنشر جهة خدمة عملاء لهذه الشركة بعد.'),
              ),
          ],
        ),
      );
      if (target == null || !context.mounted || !repo.valid) return;
      final name = '${product['name_ar'] ?? product['name'] ?? ''}',
          id = '${product['id'] ?? ''}';
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('تأكيد إرسال بطاقة المنتج'),
          content: Text('استفسار عن المنتج: $name'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('إرسال'),
            ),
          ],
        ),
      );
      if (confirmed != true || !context.mounted || !repo.valid || id.isEmpty) {
        return;
      }
      try {
        final room = await repo.create('استفسار عن منتج', 'support', [target]);
        final transport = repo as ChatEngineTransport;
        if (!repo.local) {
          await transport.engine(
            '${Uri.encodeComponent(room)}/context',
            method: 'POST',
            data: {'screen_name': 'product', 'product_id': id},
          );
        }
        await transport.engine(
          '${Uri.encodeComponent(room)}/send',
          method: 'POST',
          data: {
            'body': 'استفسار عن المنتج: $name',
            'nonce': DateTime.now().microsecondsSinceEpoch.toString(),
            'message_type': 'product_card',
            'payload': {'product_id': id},
          },
        );
        final rooms = await repo.rooms();
        if (!context.mounted || !repo.valid) return;
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => ConversationView(
              repo: repo,
              room: rooms.firstWhere((r) => r.id == room),
            ),
          ),
        );
      } catch (_) {
        if (context.mounted) {
          showAutoSnack(context, 'لم تكتمل المشاركة. تحقق من نشر المنتج وصلاحية الجهة.',);
        }
      }
    },
  );
}
