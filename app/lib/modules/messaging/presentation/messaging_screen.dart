import '../../assistant/chat_engine/presentation/chat_guest_link.dart';
import '../../assistant/chat_engine/domain/chat_engine_contract.dart';
import 'messaging_scope_gate.dart';

import 'package:go_router/go_router.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/messaging_models.dart';
import '../infrastructure/messaging_provider.dart';
import '../../assistant/presentation/local_assistant_chat.dart';
import 'messaging_dialogs.dart';
import 'conversation_view.dart';
import 'floating_conversation_page.dart';
import 'chat_style.dart';

class MessagingScreen extends ConsumerWidget {
  const MessagingScreen({this.supportFirst = false, super.key});
  final bool supportFirst;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(
      title: const Text('المحادثات'),
      actions: [
        const ChatGuestLink(),
        IconButton(
          tooltip: 'اسأل المساعد',
          onPressed: () => openLocalAssistant(context),
          icon: const Icon(Icons.smart_toy_outlined),
        ),
      ],
    ),
    body: ref
        .watch(messagingProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => const Center(
            child: Text('تعذر فتح المحادثات الآن. حاول مرة أخرى.'),
          ),
          data: (repo) => repo == null
              ? const MessagingScopeGate()
              : _Inbox(
                  key: ObjectKey(repo),
                  repo: repo,
                  supportFirst: supportFirst,
                ),
        ),
  );
}

class _Inbox extends StatefulWidget {
  const _Inbox({required this.repo, required this.supportFirst, super.key});
  final MessagingPort repo;
  final bool supportFirst;
  @override
  State<_Inbox> createState() => _InboxState();
}

class _InboxState extends State<_Inbox> {
  List<ChatRoom> rooms = [];
  List<ChatPerson> agents = [];
  bool loading = false, support = false;
  bool showArchived = false, showHidden = false;
  String filter = '', query = '';
  String? error;
  Timer? timer;
  MessagingPort get repo => widget.repo;
  @override
  void initState() {
    super.initState();
    support = widget.supportFirst;
    load();
    timer = Timer.periodic(const Duration(seconds: 5), (_) => load());
  }

  @override
  void dispose() {
    timer?.cancel();
    rooms = [];
    agents = [];
    super.dispose();
  }

  Future<void> load() async {
    if (loading || !mounted) return;
    loading = true;
    try {
      final list = await repo.rooms();
      final people = await repo.agents();
      if (!mounted) return;
      if (!repo.valid) {
        setState(() {
          rooms = [];
          agents = [];
          error = 'تغير الحساب أو الشركة. افتح المحادثات من جديد.';
        });
        return;
      }
      setState(() {
        rooms = list;
        agents = people;
        error = null;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          rooms = [];
          agents = [];
          error = repo.local
              ? 'تعذر فتح محادثات هذا الجهاز. راجع صلاحيتك ثم حدّث الصفحة.'
              : 'خدمة الرسائل غير متاحة الآن. لم تُرسل أي رسالة؛ حاول لاحقًا.';
        });
      }
    } finally {
      loading = false;
    }
  }

  Future<void> open(ChatRoom room) async {
    if (!repo.valid) return;
    if (room.state == 'invited') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('دعوة إلى محادثة'),
          content: Text(
            'هل ترغب في الانضمام إلى «${room.title}»؟ لن تظهر لك الرسائل السابقة للانضمام.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('ليس الآن'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('قبول الدعوة'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted || !repo.valid) return;
      try {
        await repo.accept(room.id);
      } catch (_) {
        if (mounted) setState(() => error = friendlyChatError());
        return;
      }
    }
    if (!mounted || !repo.valid) return;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => FloatingConversationPage(
          title: room.title,
          subtitle: room.kind == 'group'
              ? 'مجموعة خاصة'
              : 'محادثة داخل التطبيق',
          child: ConversationView(repo: repo, room: room),
        ),
      ),
    );
    await load();
  }

  Future<void> assistantConversation() async {
    if (repo is! ChatEngineTransport) return;
    try {
      final result = await (repo as ChatEngineTransport).engine(
        'assistant-room',
        method: 'POST',
      );
      if (!mounted || !repo.valid) return;
      await load();
      final matching = rooms.where((r) => r.id == (result as Map)['id']);
      if (matching.isNotEmpty) await open(matching.first);
    } catch (_) {
      if (mounted) setState(() => error = friendlyChatError());
    }
  }

  Future<void> create({bool handoff = false}) async {
    try {
      final id = await createConversation(context, repo, support: handoff);
      if (!mounted || id == null || !repo.valid) return;
      await load();
      final matches = rooms.where((r) => r.id == id);
      if (matches.isNotEmpty) await open(matches.first);
    } catch (_) {
      if (mounted) setState(() => error = friendlyChatError());
    }
  }

  Future<void> contact(ChatPerson p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('مراسلة ${p.name}'),
        content: const Text(
          'ستفتح محادثة جديدة داخل التطبيق. لن تُرسل أسئلتك السابقة أو بياناتك الخاصة تلقائيًا.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('فتح المحادثة'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted || !repo.valid) return;
    try {
      final id = await repo.create('خدمة العملاء', 'support', [p.id]);
      if (!mounted || !repo.valid) return;
      await load();
      final room = rooms.where((r) => r.id == id);
      if (room.isNotEmpty) await open(room.first);
    } catch (_) {
      if (mounted) setState(() => error = friendlyChatError());
    }
  }

  @override
  Widget build(BuildContext context) {
    final labels = {'', ...rooms.map((r) => r.label)};
    final shown = rooms
        .where(
          (r) =>
              r.archived == showArchived &&
              r.hidden == showHidden &&
              (filter.isEmpty || r.label == filter) &&
              r.title.toLowerCase().contains(query.toLowerCase()),
        )
        .toList();
    shown.sort((a, b) => (b.pinned ? 1 : 0).compareTo(a.pinned ? 1 : 0));
    final people = agents
        .where(
          (p) =>
              p.id != repo.user &&
              (p.name.toLowerCase().contains(query.toLowerCase()) ||
                  p.phone.contains(query)),
        )
        .toList();
    return Column(
      children: [
        Wrap(
          spacing: 8,
          children: [
            FilterChip(
              label: const Text('الأرشيف'),
              selected: showArchived,
              onSelected: (v) => setState(() => showArchived = v),
            ),
            if (repo.canManage)
              FilterChip(
                label: const Text('المخفية من واجهتي'),
                selected: showHidden,
                onSelected: (v) => setState(() => showHidden = v),
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: TextField(
            onChanged: (v) => setState(() => query = v.trim()),
            decoration: InputDecoration(
              hintText: 'بحث بالاسم أو رقم خدمة العملاء المنشور',
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: const Color(0xfff1f5f8),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              Expanded(
                child: SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(
                      value: false,
                      label: Text('الرسائل'),
                      icon: Icon(Icons.chat_bubble_outline),
                    ),
                    ButtonSegment(
                      value: true,
                      label: Text('خدمة العملاء'),
                      icon: Icon(Icons.support_agent),
                    ),
                  ],
                  selected: {support},
                  onSelectionChanged: (v) => setState(() => support = v.first),
                ),
              ),
              if (repo is ChatEngineTransport)
                IconButton(
                  tooltip: 'محادثة المساعد المحفوظة',
                  onPressed: assistantConversation,
                  icon: const Icon(Icons.smart_toy_outlined),
                ),
              IconButton(
                tooltip: 'تحديث المحادثات',
                onPressed: load,
                icon: const Icon(Icons.refresh),
              ),
              if (repo.canManage)
                IconButton(
                  tooltip: 'إدارة خدمة العملاء',
                  onPressed: () async {
                    await manageService(context, repo);
                    await load();
                  },
                  icon: const Icon(Icons.manage_accounts_outlined),
                ),
            ],
          ),
        ),
        if (repo.local)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Text(
              'المحادثات على هذا الجهاز فقط. المراسلة بين أجهزة مختلفة غير مفعلة هنا.',
              style: TextStyle(fontSize: 12, color: chatNavy),
            ),
          ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(error!, style: const TextStyle(color: Colors.red)),
          ),
        if (!support)
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (final label in labels)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: ChoiceChip(
                      label: Text(chatLabels[label] ?? label),
                      selected: filter == label,
                      onSelected: (_) => setState(() => filter = label),
                    ),
                  ),
              ],
            ),
          ),
        Expanded(
          child: ChatBackground(
            child: support
                ? ListView(
                    children: [
                      if (people.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(30),
                          child: Text(
                            'لم تُنشر جهة خدمة عملاء مطابقة بعد. يمكنك سؤال المساعد أو مراجعة مسؤول الشركة.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      for (final p in people)
                        Card(
                          color: Colors.white,
                          margin: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          child: ListTile(
                            leading: const CircleAvatar(
                              backgroundColor: Color(0xffe1edf9),
                              child: Icon(Icons.support_agent, color: chatNavy),
                            ),
                            title: Text(p.name),
                            subtitle: p.phone.isEmpty
                                ? const Text('مراسلة داخل التطبيق')
                                : Text(
                                    p.phone,
                                    textDirection: TextDirection.ltr,
                                  ),
                            trailing: const Icon(
                              Icons.chat_outlined,
                              color: chatNavy,
                            ),
                            onTap: () => contact(p),
                          ),
                        ),
                    ],
                  )
                : ListView(
                    children: [
                      if (shown.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(30),
                          child: Text(
                            'لا توجد محادثات بعد. ابدأ محادثة خاصة أو تواصل مع خدمة العملاء.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      for (final r in shown)
                        Card(
                          color: Colors.white,
                          margin: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 5,
                          ),
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: conversationColor(r.label)
                                  .withValues(alpha: .12),
                              child: Icon(
                                r.kind == 'group'
                                    ? Icons.groups_outlined
                                    : Icons.chat_bubble_outline,
                                color: conversationColor(r.label),
                              ),
                            ),
                            title: Text(
                              '${r.pinned ? '📌 ' : ''}${r.title}${r.unread > 0 ? ' (${r.unread})' : ''}',
                            ),
                            subtitle: Text(
                              r.state == 'invited'
                                  ? 'دعوة بانتظار موافقتك'
                                  : r.kind == 'group'
                                  ? 'مجموعة خاصة'
                                  : r.kind == 'support'
                                  ? 'خدمة العملاء'
                                  : 'محادثة فردية',
                            ),
                            trailing: r.label.isEmpty
                                ? null
                                : Icon(
                                    Icons.circle,
                                    size: 12,
                                    color: conversationColor(r.label),
                                  ),
                            onTap: () => open(r),
                          ),
                        ),
                    ],
                  ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: chatNavy,
                padding: const EdgeInsets.all(16),
              ),
              onPressed: repo.valid ? () => create(handoff: support) : null,
              icon: Icon(
                support ? Icons.support_agent : Icons.add_comment_outlined,
              ),
              label: Text(
                support ? 'اختيار جهة خدمة العملاء' : 'محادثة أو مجموعة جديدة',
              ),
            ),
          ),
        ),
      ],
    );
  }
}

GoRoute nativeMessagingRoute() => GoRoute(
  path: '/messages',
  builder: (_, state) => MessagingScreen(
    supportFirst: state.uri.queryParameters['support'] == '1',
  ),
);
