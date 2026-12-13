import 'dart:async';

import 'assistant_avatar.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../domain/assistant_intent.dart';
import '../domain/assistant_context.dart';
import '../domain/assistant_follow_up.dart';
import '../application/local_assistant_engine.dart';
import '../domain/assistant_contracts.dart';
import '../infrastructure/local_assistant_service.dart';
import 'assistant_chat_widgets.dart';
import 'assistant_chat_header.dart';
import 'assistant_persona_selector.dart';
import '../infrastructure/assistant_appearance_store.dart';
import 'assistant_preferences_dialog.dart';
import '../../messaging/presentation/chat_style.dart';
import '../../messaging/presentation/floating_conversation_page.dart';

Future<void> openLocalAssistant(BuildContext context) {
  // Capture the underlying screen BEFORE the modal; never infer context from
  // answer text, route query parameters or a previous user's conversation.
  String path;
  try {
    path = GoRouterState.of(context).uri.path;
  } catch (_) {
    path = '/';
  }
  return Navigator.of(context, rootNavigator: true).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => FloatingConversationPage(
        title: 'مساعدك الذكي',
        subtitle: 'دردشة سياقية تتبع الشاشة الحالية',
        leading: const Icon(Icons.smart_toy_outlined),
        child: LocalAssistantChat(screenPath: path),
      ),
    ),
  );
}


class LocalAssistantChat extends ConsumerWidget {
  const LocalAssistantChat({
    this.elapsedMilliseconds,
    this.screenPath = '/',
    super.key,
  });
  final int Function()? elapsedMilliseconds;
  final String screenPath;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final media = MediaQuery.of(context);
    final usableHeight = media.size.height - media.viewInsets.bottom;
    final height = usableHeight < 520
        ? usableHeight * .94
        : usableHeight.clamp(520.0, 820.0).toDouble();
    final state = ref.watch(localAssistantServiceProvider);
    return Theme(
      data: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff174d7b)),
        useMaterial3: true,
        fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
      ),
      child: Material(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: SizedBox(
            height: height,
            child: state.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => const Center(
                child: Text('تعذر فتح المساعد المحلي. لم تُنفذ عملية.'),
              ),
              data: (service) =>
                  service == null || !service.settings.enabled || !service.valid
                  ? const Center(
                      child: Text('المساعد غير مفعل أو تغير نطاق الصلاحيات.'),
                    )
                  : _ChatBody(
                      key: ObjectKey(service),
                      service: service,
                      initialPersona: ref
                          .watch(assistantAppearanceProvider)
                          .persona,
                      screen: assistantScreen(screenPath),
                      elapsedMilliseconds: elapsedMilliseconds,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChatBody extends StatefulWidget {
  const _ChatBody({
    required this.service,
    required this.initialPersona,
    required this.screen,
    this.elapsedMilliseconds,
    super.key,
  });
  final LocalAssistantService service;
  final AssistantPersona initialPersona;
  final AssistantScreen screen;
  final int Function()? elapsedMilliseconds;
  @override
  State<_ChatBody> createState() => _ChatBodyState();
}

class _ChatBodyState extends State<_ChatBody> {
  final query = TextEditingController(), scroll = ScrollController();
  final history =
      <
        ({String question, String resolved, AssistantAnswer answer, int born})
      >[];
  final clock = Stopwatch()..start();
  final preferences = AssistantSessionPreferences();
  int get elapsed =>
      widget.elapsedMilliseconds?.call() ?? clock.elapsedMilliseconds;
  Timer? timer;
  bool busy = false, expired = false;
  String? note;
  late AssistantPersona persona = widget.initialPersona;
  void clear() {
    history.clear();
    query.clear();
    preferences.clear();
    note = null;
  }

  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (!widget.service.valid) {
        if (!expired) {
          setState(() {
            clear();
            preferences.consent(false);
            expired = true;
          });
        }
        return;
      }
      final ttl = widget.service.settings.memoryMinutes * 60000;
      final count = history.length;
      if (ttl > 0) history.removeWhere((row) => elapsed - row.born >= ttl);
      preferences.interests(elapsed);
      if (history.length != count) setState(() {});
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    clock.stop();
    history.clear();
    preferences.consent(false);
    query.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> ask([String? refresh]) async {
    if (busy || expired || !widget.service.valid) return;
    final text = (refresh ?? query.text).trim();
    if (text.isEmpty) return;
    setState(() {
      busy = true;
      note = null;
    });
    final sourceIds = history.isNotEmpty && !history.last.answer.private
        ? history.last.answer.sources
        : const <String>[];
    final skus = sourceIds.any((s) => s.startsWith('product:'))
        ? widget.service.productCards(sourceIds).map((p) => p['sku']!).toList()
        : const <String>[];
    final resolved = assistantFollowUpQuery(text, skus);
    final answer = await widget.service.engine.answer(
      widget.service.scope,
      resolved,
      agent: switch (persona) {
        AssistantPersona.sales => AssistantAgent.sales,
        AssistantPersona.personal => AssistantAgent.personal,
        AssistantPersona.merchant => AssistantAgent.activityAdvisor,
        AssistantPersona.customerService => AssistantAgent.customerSupport,
      },
    );
    try {
      await widget.service.archiveExchange(text, answer.text);
    } catch (_) {
      if (mounted) {
        setState(
          () => note = 'تعذر حفظ سجل المحادثة؛ لا يُعد هذا تأكيد أرشفة.',
        );
      }
    }
    if (!mounted) return;
    if (!widget.service.valid) {
      setState(() {
        clear();
        expired = true;
        busy = false;
      });
      return;
    }
    setState(() {
      if (widget.service.settings.memoryMinutes == 0) history.clear();
      history.add((
        question: text,
        resolved: resolved,
        answer: answer,
        born: elapsed,
      ));
      if (history.length > 12) history.removeAt(0);
      if (!answer.refused && !answer.private) {
        preferences.observe(assistantIntent(text), elapsed);
      }
      query.clear();
      busy = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && scroll.hasClients) {
        scroll.jumpTo(scroll.position.maxScrollExtent);
      }
    });
  }

  Future<void> suggest(String question, AssistantAnswer answer) async {
    if (busy ||
        !widget.service.canManage ||
        answer.refused ||
        answer.private ||
        answer.sources.isEmpty) {
      return;
    }
    setState(() => busy = true);
    try {
      await widget.service.saveDraft(
        question,
        answer.text,
        sources: answer.sources,
      );
      if (mounted) {
        setState(() {
          history.clear();
          note = 'حُفظ اقتراحك للمراجعة قبل نشره.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => note = 'تعذر حفظ المسودة؛ راجع السياق والصلاحية.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  bool allowedRoute(String route) {
    if (!widget.service.valid) return false;
    final allowed = {
      for (final intent in AssistantIntent.values)
        assistantActionRoute(intent, widget.service.scope.permissions),
    };
    return allowed.contains(route) ||
        widget.service
            .productCards(history.expand((row) => row.answer.sources).toList())
            .any((p) => p['path'] == route);
  }

  Future<void> navigateSource(String route) async {
    if (busy || expired || !allowedRoute(route)) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('فتح الصفحة'),
        content: const Text(
          'ستُفتح الصفحة للاطلاع. لن يتم إرسال طلب أو تأكيد دفعة؛ راجع التفاصيل وأكّد الإجراء من صفحته.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('فتح المصدر'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted || expired || !allowedRoute(route)) return;
    final router = GoRouter.of(context);
    Navigator.pop(context);
    router.push(route);
  }

  Future<void> customize() async {
    final result = await assistantPreferenceDialog(
      context,
      preferences.enabled,
    );
    if (result != null && mounted && widget.service.valid) {
      setState(() => preferences.consent(result));
    }
  }

  @override
  Widget build(BuildContext context) {
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    final prompts = expired
        ? const <AssistantPrompt>[]
        : assistantPrompts(
            widget.screen,
            widget.service.scope,
            persona: persona,
            interests: preferences.interests(elapsed),
          );
    return ChatBackground(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
        child: Column(
          children: [
            AssistantChatHeader(
              persona: persona,
              expression: expired ||
                      note != null ||
                      (history.isNotEmpty && history.last.answer.refused)
                  ? AssistantExpression.alert
                  : busy
                  ? AssistantExpression.thinking
                  : history.isNotEmpty
                  ? AssistantExpression.success
                  : AssistantExpression.idle,
              arabic: arabic,
              disabled: busy || expired,
              onChat: () => openInAppMessages(context, support: false),
              onPreferences: customize,
              onClear: () => setState(clear),
              onClose: () => Navigator.pop(context),
            ),
            AssistantPersonaSelector(
              persona: persona,
              disabled: busy || expired,
              onChanged: (p) => setState(() {
                persona = p;
                history.clear();
              }),
            ),
            Semantics(
              liveRegion: true,
              child: Text(
                expired
                    ? (arabic
                          ? 'تغير حسابك أو شركتك. افتح المحادثة من جديد.'
                          : 'Your account or company changed. Reopen the assistant.')
                    : busy
                    ? (arabic ? 'جارٍ إعداد الإجابة…' : 'Preparing an answer…')
                    : note ?? (arabic ? 'اسأل عن متجرك' : 'Ask about your store'),
                style: const TextStyle(fontSize: 11, color: Color(0xff40576a)),
              ),
            ),
            Expanded(
              child: ListView(
                controller: scroll,
                padding: const EdgeInsets.only(top: 12),
                children: [
                  if (history.isEmpty)
                    AssistantWelcome(
                      persona: persona,
                      arabic: arabic,
                      greetingName: widget.service.greetingName,
                      screenLabel: assistantScreenTitle(widget.screen, arabic),
                    ),
                  if (history.isEmpty && prompts.isNotEmpty)
                    AssistantSuggestions(
                      prompts: prompts,
                      screen: widget.screen,
                      onPick: busy
                          ? null
                          : (text) => setState(() {
                              query.text = text;
                              query.selection = TextSelection.collapsed(
                                offset: text.length,
                              );
                            }),
                    ),
                  for (final row in history)
                    AssistantMessage(
                      question: row.question,
                      answer: row.answer,
                      service: widget.service,
                      busy: busy || expired,
                      onNavigate: navigateSource,
                      onRefresh: () => ask(row.resolved),
                      onSuggest: () => suggest(row.question, row.answer),
                    ),
                ],
              ),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: TextField(
                    controller: query,
                    enabled: !busy && !expired,
                    maxLength: 2000,
                    minLines: 1,
                    maxLines: 3,
                    decoration: InputDecoration(
                      labelText: arabic ? 'سؤالك للمساعد' : 'Ask the assistant',
                      hintText: arabic ? 'اسم صنف أو سؤال…' : 'Product name or question…',
                      border: const OutlineInputBorder(
                        borderRadius: BorderRadius.all(Radius.circular(16)),
                      ),
                    ),
                    onSubmitted: (_) => ask(),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton.filled(
                  tooltip: arabic ? 'إرسال' : 'Send',
                  onPressed: busy || expired ? null : ask,
                  icon: busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(),
                        )
                      : const Icon(Icons.send_outlined),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
