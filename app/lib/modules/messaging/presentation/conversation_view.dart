import 'dart:async';

import '../../assistant/chat_engine/domain/chat_engine_contract.dart';
import '../../assistant/chat_engine/presentation/chat_engine_view.dart';

import 'package:flutter/material.dart';

import '../domain/messaging_models.dart';
import 'chat_style.dart';
import 'chat_data_actions.dart';
import 'package:app/core/widgets/status_snack.dart';

class ConversationView extends StatefulWidget {
  const ConversationView({required this.repo, required this.room, super.key});
  final MessagingPort repo;
  final ChatRoom room;
  @override
  State<ConversationView> createState() => _ConversationViewState();
}

class _ConversationViewState extends State<ConversationView> {
  final input = TextEditingController(), scroll = ScrollController();
  List<ChatMessage> rows = [];
  Timer? timer;
  bool busy = false, loading = false;
  String? error, nonce, nonceBody;
  bool member = true;
  MessagingPort get repo => widget.repo;
  @override
  void initState() {
    super.initState();
    load();
    timer = Timer.periodic(const Duration(seconds: 3), (_) => load());
  }

  @override
  void dispose() {
    timer?.cancel();
    rows.clear();
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> load() async {
    if (!mounted || loading) return;
    if (!repo.valid) {
      setState(() {
        rows = [];
        input.clear();
        error = 'تغير الحساب أو الشركة. افتح المحادثة من جديد.';
        member = false;
      });
      return;
    }
    loading = true;
    try {
      final data = await repo.messages(widget.room.id);
      if (!mounted) return;
      if (!repo.valid) {
        setState(() {
          rows = [];
          input.clear();
          member = false;
        });
        return;
      }
      final changed =
          data.length != rows.length ||
          data.isNotEmpty && (rows.isEmpty || data.last.id != rows.last.id);
      setState(() {
        rows = data;
        error = null;
        member = true;
      });
      if (changed) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && scroll.hasClients) {
            scroll.jumpTo(scroll.position.maxScrollExtent);
          }
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          rows = [];
          member = false;
          error =
              'تعذر فتح الرسائل. تحقق من الاتصال والعضوية ثم حدّث المحادثة.';
        });
      }
    } finally {
      loading = false;
    }
  }

  Future<void> send() async {
    if (busy || !member || !repo.valid) return;
    final body = input.text.trim();
    if (body.isEmpty) return;
    if (nonceBody != body) {
      nonce = DateTime.now().microsecondsSinceEpoch.toString();
      nonceBody = body;
    }
    setState(() => busy = true);
    try {
      await repo.send(widget.room.id, body, nonce!);
      if (!mounted) return;
      if (!repo.valid) {
        setState(() {
          rows = [];
          input.clear();
          member = false;
        });
        return;
      }
      input.clear();
      nonce = null;
      nonceBody = null;
      await load();
    } catch (_) {
      if (mounted) setState(() => error = friendlyChatError());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> leave() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('مغادرة المحادثة'),
        content: const Text(
          'ستفقد الوصول إلى الرسائل. لا يُحذف السجل من لدى المشاركين الآخرين.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('مغادرة'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted || !repo.valid) return;
    try {
      await repo.leave(widget.room.id);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) setState(() => error = friendlyChatError());
    }
  }

  Future<void> tag() async {
    final field = TextEditingController();
    try {
      final label = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('قائمة المحادثة'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('التصنيف خاص بك؛ لا يغيّر طلبًا أو حالة دفع.'),
                for (final e in chatLabels.entries)
                  ListTile(
                    leading: CircleAvatar(
                      radius: 7,
                      backgroundColor: conversationColor(e.key),
                    ),
                    title: Text(e.value),
                    onTap: () => Navigator.pop(ctx, e.key),
                  ),
                TextField(
                  controller: field,
                  maxLength: 32,
                  decoration: const InputDecoration(labelText: 'قائمة جديدة'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, field.text.trim()),
              child: const Text('حفظ القائمة'),
            ),
          ],
        ),
      );
      if (label != null && repo.valid) {
        await repo.label(widget.room.id, label);
        if (mounted) {
          showAutoSnack(context, 'حُفظ تصنيف المحادثة.');
        }
      }
    } catch (_) {
      if (mounted) setState(() => error = friendlyChatError());
    } finally {
      field.dispose();
    }
  }

  @override
  Widget build(BuildContext context) => repo is ChatEngineTransport
      ? ChatEngineView(repo: repo, room: widget.room)
      : Scaffold(
          backgroundColor: chatPink,
          appBar: AppBar(
            backgroundColor: Colors.white,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.room.title),
                Text(
                  widget.room.kind == 'group'
                      ? 'مجموعة خاصة'
                      : 'محادثة داخل التطبيق',
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'قوائم المحادثة',
                onPressed: busy ? null : tag,
                icon: const Icon(Icons.label_outline),
              ),
              IconButton(
                tooltip: 'تحديث الرسائل',
                onPressed: load,
                icon: const Icon(Icons.refresh),
              ),
              IconButton(
                tooltip: 'تصدير أو تفريغ الدردشة',
                onPressed: () => ChatDataActions.showSheet(
                  context,
                  database: (repo as dynamic).store.database as dynamic,
                  roomId: widget.room.id,
                  roomTitle: widget.room.title,
                  messages: [
                    for (final m in rows)
                      (
                        senderName: m.senderName,
                        body: m.body,
                        createdAt: m.created,
                      ),
                  ],
                ),
                icon: const Icon(Icons.more_vert),
              ),
              IconButton(
                tooltip: 'مغادرة المحادثة',
                onPressed: busy ? null : leave,
                icon: const Icon(Icons.logout),
              ),
            ],
          ),
          body: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    repo.local
                        ? 'على هذا الجهاز فقط • لم تُرسل الرسائل إلى جهاز آخر'
                        : 'داخل التطبيق • حفظ الرسالة في السيرفر لا يعني أن الطرف الآخر قرأها',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12, color: chatNavy),
                  ),
                ),
                if (error != null)
                  Semantics(
                    liveRegion: true,
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(
                        error!,
                        style: const TextStyle(color: Colors.red),
                      ),
                    ),
                  ),
                Expanded(
                  child: ChatBackground(
                    child: ListView.builder(
                      controller: scroll,
                      padding: const EdgeInsets.all(14),
                      itemCount: rows.isEmpty ? 1 : rows.length,
                      itemBuilder: (ctx, i) {
                        if (rows.isEmpty) {
                          return const Padding(
                            padding: EdgeInsets.all(24),
                            child: Text(
                              'ابدأ برسالة ترحيب. لا ترسل كلمات المرور أو رموز التحقق.',
                              textAlign: TextAlign.center,
                            ),
                          );
                        }
                        final m = rows[i], mine = m.sender == repo.user;
                        final at = DateTime.tryParse(m.created)?.toLocal();
                        return Align(
                          alignment: mine
                              ? AlignmentDirectional.centerEnd
                              : AlignmentDirectional.centerStart,
                          child: Container(
                            constraints: const BoxConstraints(maxWidth: 520),
                            margin: EdgeInsetsDirectional.only(
                              start: mine ? 34 : 0,
                              end: mine ? 0 : 34,
                              bottom: 10,
                            ),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: mine
                                  ? const Color(0xffe1edf9)
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  mine
                                      ? 'أنت'
                                      : widget.room.kind == 'support'
                                      ? 'خدمة العملاء'
                                      : m.senderName,
                                  style: const TextStyle(
                                    color: chatNavy,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12,
                                  ),
                                ),
                                SelectableText(
                                  m.body,
                                  style: const TextStyle(
                                    color: Color(0xff172f42),
                                    height: 1.5,
                                  ),
                                ),
                                if (at != null)
                                  Text(
                                    '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}',
                                    style: const TextStyle(
                                      fontSize: 10,
                                      color: Colors.blueGrey,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                ColoredBox(
                  color: Colors.white,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: input,
                            enabled: !busy && member && repo.valid,
                            minLines: 1,
                            maxLines: 4,
                            maxLength: 4000,
                            decoration: InputDecoration(
                              hintText: 'اكتب رسالة…',
                              counterText: '',
                              filled: true,
                              fillColor: chatPink,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(24),
                                borderSide: BorderSide.none,
                              ),
                            ),
                            onSubmitted: (_) => send(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filled(
                          tooltip: 'إرسال الرسالة',
                          onPressed: busy || !member || !repo.valid
                              ? null
                              : send,
                          style: IconButton.styleFrom(
                            backgroundColor: chatNavy,
                          ),
                          icon: busy
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(),
                                )
                              : const Icon(Icons.send_rounded),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
}
