import 'chat_product_card.dart';
import 'chat_engine_quick_emojis.dart';
import 'chat_voice.dart';
import 'chat_engine_composer.dart';
import 'chat_engine_strings.dart';
import '../domain/chat_engine_contract.dart';
import '../infrastructure/device_downloads.dart';
import '../infrastructure/chat_local_notifications.dart';
import 'chat_local_actions.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import '../../../messaging/domain/messaging_models.dart';
import '../application/chat_engine_controller.dart';
import '../infrastructure/chat_media_upload.dart';
import 'chat_engine_settings.dart';
import 'package:app/core/widgets/status_snack.dart';
part 'chat_engine_bubble.dart';

class ChatEngineView extends StatefulWidget {
  const ChatEngineView({required this.repo, required this.room, super.key});
  final MessagingPort repo;
  final ChatRoom room;
  @override
  State<ChatEngineView> createState() => _ChatEngineViewState();
}

class _ChatEngineViewState extends State<ChatEngineView>
    with _ChatEngineBubbles {
  @override
  late final ChatEngineController engine;
  String search = '';
  bool uploadBusy = false;
  final Map<String, GlobalKey> messageKeys = {};
  bool visibilityScheduled = false;
  void scheduleVisibleRead() {
    if (visibilityScheduled || !mounted) return;
    visibilityScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      visibilityScheduled = false;
      if (!mounted ||
          !engine.live ||
          !engine.foreground ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      final size = MediaQuery.sizeOf(context), visible = <String>[];
      for (final entry in messageKeys.entries) {
        final box = entry.value.currentContext?.findRenderObject();
        if (box is! RenderBox || !box.attached || !box.hasSize) continue;
        final offset = box.localToGlobal(Offset.zero);
        final rect = offset & box.size;
        if (rect.top >= 80 &&
            rect.bottom <=
                size.height - MediaQuery.viewInsetsOf(context).bottom - 90) {
          visible.add(entry.key);
        }
      }
      unawaited(engine.acknowledgeVisible(visible));
    });
  }

  @override
  void initState() {
    super.initState();
    engine = ChatEngineController(widget.repo, widget.room);
    ChatLocalNotifications.openRoom = widget.room.id;
  }

  @override
  void dispose() {
    ChatLocalNotifications.openRoom = null;
    engine.dispose();
    super.dispose();
  }

  @override
  Future<void> options(Map<String, dynamic> m) async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                children: [
                  for (final emoji in ['❤️', '👍', '😂', '🙏', '😮', '😢'])
                    TextButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        unawaited(engine.react(m, emoji));
                      },
                      child: _chatEmoji(emoji, 26),
                    ),
                ],
              ),
              ListTile(
                leading: const Icon(Icons.reply),
                title: Text(chatEngineText(context, 'reply')),
                onTap: () {
                  engine.selectReply(m);
                  Navigator.pop(ctx);
                },
              ),
              ListTile(
                leading: const Icon(Icons.forward),
                title: Text(chatEngineText(context, 'forward')),
                onTap: () {
                  Navigator.pop(ctx);
                  unawaited(forward(m));
                },
              ),
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text(
                  'سجل محفوظ لحماية حقوق الطرفين. لا تعديل ولا حذف بعد الإرسال.',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> forward(Map<String, dynamic> m) async {
    final rooms = await widget.repo.rooms();
    if (!mounted || !engine.live) return;
    final target = await showDialog<ChatRoom>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(chatEngineText(context, 'forwardTitle')),
        children: [
          for (final room in rooms.where(
            (r) => r.id != widget.room.id && r.state == 'active',
          ))
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, room),
              child: Text(room.title),
            ),
        ],
      ),
    );
    if (target == null || !mounted || !engine.live) return;
    if (m['message_type'] != 'text') {
      showAutoSnack(context, chatEngineText(context, 'mediaForward'));
      return;
    }
    try {
      await engine.transport.engine(
        '${Uri.encodeComponent(target.id)}/send',
        method: 'POST',
        data: {
          'body': m['body'],
          'nonce': DateTime.now().microsecondsSinceEpoch.toString(),
          'message_type': 'text',
          'forwarded_from_id': m['id'],
        },
      );
      if (mounted) {
        showAutoSnack(context, chatEngineText(context, 'forwardSuccess'));
      }
    } catch (_) {
      if (mounted) {
        showAutoSnack(context, chatEngineText(context, 'forwardError'));
      }
    }
  }

  Future<void> summary() async {
    final result = await engine.summary();
    if (!mounted || result == null) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(chatEngineText(context, 'summaryTitle')),
        content: Text(
          '${result['summary']}\n\n${chatEngineText(context, 'suggestionPrefix')} ${result['suggestion']}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(chatEngineText(context, 'close')),
          ),
          FilledButton(
            onPressed: () {
              engine.input.text = '${result['suggestion']}';
              Navigator.pop(ctx);
            },
            child: Text(chatEngineText(context, 'insertDraft')),
          ),
        ],
      ),
    );
  }

  Future<void> attach() async {
    if (uploadBusy || !engine.live) return;
    setState(() => uploadBusy = true);
    try {
      final media = await ChatMediaUpload.pickAndUpload(
        engine.transport,
        widget.room.id,
        () => mounted && engine.live,
      );
      if (!mounted || media == null || !engine.live) return;
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(chatEngineText(context, 'attachTitle')),
          content: Text(media['name']!),
          actions: [
            ChatLocalActions(engine: engine),
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(chatEngineText(context, 'cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(chatEngineText(context, 'confirmSend')),
            ),
          ],
        ),
      );
      if (confirm == true && engine.live) {
        engine.input.text = media['name']!;
        await engine.send(type: media['type']!, mediaId: media['media_id']);
      }
    } catch (_) {
      if (mounted) {
        showAutoSnack(context, 'تعذر رفع المرفق. تحقق من تفعيل التخزين السحابي ونوع الملف وحجمه.',);
      }
    } finally {
      if (mounted) setState(() => uploadBusy = false);
    }
  }

  @override
  Future<void> openMedia(Map<String, dynamic> m) async {
    try {
      final result = Map<String, dynamic>.from(
        await engine.transport.engine(
          '${engine.path}/media/${Uri.encodeComponent('${m['id']}')}',
        ) as Map,
      );
      if (!mounted || !engine.live) return;
      if (result['provider'] == 'local' &&
          engine.transport is ChatBinaryTransport) {
        final bytes = await (engine.transport as ChatBinaryTransport)
            .engineBytes('${result['content_path']}');
        await ChatDeviceDownloads.save(
          bytes,
          'AlABER-${DateTime.now().millisecondsSinceEpoch}.${result['mime'] == 'application/pdf'
              ? 'pdf'
              : result['mime'] == 'image/jpeg'
              ? 'jpg'
              : result['mime'] == 'video/mp4'
              ? 'mp4'
              : 'bin'}',
          '${result['mime']}',
        );
      }
    } catch (_) {
      if (mounted) {
        showAutoSnack(context, chatEngineText(context, 'mediaError'));
      }
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: engine,
    builder: (_, child) {
      scheduleVisibleRead();
      final theme = '${engine.preferences['theme'] ?? 'rose'}',
          visible = engine.rows
              .where(
                (m) =>
                    '${m['body']}'.toLowerCase().contains(search.toLowerCase()),
              )
              .toList();
      return Scaffold(
        backgroundColor: chatThemeColor(theme),
        appBar: AppBar(
          backgroundColor: Colors.white,
          title: Text(widget.room.title),
          actions: [
            IconButton(
              tooltip: chatEngineText(context, 'summary'),
              onPressed: summary,
              icon: const Icon(Icons.auto_awesome_outlined),
            ),
            IconButton(
              tooltip: chatEngineText(context, 'settings'),
              onPressed: () => showChatEngineSettings(context, engine),
              icon: const Icon(Icons.tune),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(
                  widget.repo.local
                      ? chatEngineText(context, 'local')
                      : engine.connected
                      ? chatEngineText(context, 'connected')
                      : chatEngineText(context, 'reconnecting'),
                  style: TextStyle(
                    fontSize: 11,
                    color: theme == 'dark' ? Colors.white : Colors.blueGrey,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: TextField(
                  decoration: InputDecoration(
                    hintText: chatEngineText(context, 'search'),
                    prefixIcon: Icon(Icons.search),
                    filled: true,
                    fillColor: Colors.white,
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => search = v),
                ),
              ),
              if (engine.error != null)
                Semantics(
                  liveRegion: true,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(
                      engine.error!,
                      style: const TextStyle(color: Colors.red),
                    ),
                  ),
                ),
              Expanded(
                child: NotificationListener<ScrollNotification>(
                  onNotification: (_) {
                    scheduleVisibleRead();
                    return false;
                  },
                  child: ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.all(12),
                    itemCount: visible.length,
                    itemBuilder: (_, i) {
                      final row = visible[visible.length - 1 - i];
                      return KeyedSubtree(
                        key: messageKeys.putIfAbsent(
                          '${row['id']}',
                          () => GlobalKey(),
                        ),
                        child: bubble(row),
                      );
                    },
                  ),
                ),
              ),
              if (engine.typingUser != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(
                      chatEngineText(context, 'typing'),
                      style: const TextStyle(color: Colors.blueGrey),
                    ),
                  ),
                ),
              if (engine.smartReplies.isNotEmpty) smartReplyStrip(),
              if (engine.reply != null)
                ColoredBox(
                  color: const Color(0xffeaf1f8),
                  child: ListTile(
                    dense: true,
                    title: Text(
                      '${engine.reply!['body']}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: IconButton(
                      tooltip: chatEngineText(context, 'replyCancel'),
                      onPressed: () {
                        engine.reply = null;
                        engine.changed();
                      },
                      icon: const Icon(Icons.close),
                    ),
                  ),
                ),
              ChatEngineQuickEmojis(onSelect: (emoji) => engine.input.text += emoji),
              ChatEngineComposer(
                engine: engine,
                roomId: widget.room.id,
                local: widget.repo.local,
                uploadBusy: uploadBusy,
                onAttach: attach,
                onVoice: (file, wave) =>
                    uploadChatVoice(context, engine, file, wave),
              ),
            ],
          ),
        ),
      );
    },
  );
}
