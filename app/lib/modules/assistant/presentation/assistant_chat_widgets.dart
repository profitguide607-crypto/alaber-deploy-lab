import 'package:go_router/go_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../domain/assistant_context.dart';
import '../domain/assistant_contracts.dart';
import '../domain/assistant_intent.dart';
import '../../messaging/presentation/chat_style.dart';
import '../infrastructure/local_assistant_service.dart';
import 'assistant_chat_header.dart';
import 'package:app/core/widgets/status_snack.dart';

class AssistantSuggestions extends StatelessWidget {
  const AssistantSuggestions({
    required this.prompts,
    required this.screen,
    required this.onPick,
    super.key,
  });
  final List<AssistantPrompt> prompts;
  final AssistantScreen screen;
  final ValueChanged<String>? onPick;
  @override
  Widget build(BuildContext context) {
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        arabic
            ? 'اقتراحات • ${assistantScreenTitle(screen, true)}'
            : 'Suggested • ${assistantScreenTitle(screen, false)}',
        style: const TextStyle(fontSize: 12, color: Color(0xff40576a)),
      ),
      for (final prompt in prompts)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: onPick == null ? null : () => onPick!(prompt.text),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.chat_bubble_outline,
                      color: chatNavy,
                      size: 19,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        prompt.text,
                        style: const TextStyle(color: chatNavy, fontSize: 14),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
    ],
  );
  }
}

class AssistantMessage extends StatelessWidget {
  const AssistantMessage({
    required this.question,
    required this.answer,
    required this.service,
    required this.busy,
    required this.onNavigate,
    required this.onRefresh,
    required this.onSuggest,
    super.key,
  });
  final String question;
  final AssistantAnswer answer;
  final LocalAssistantService service;
  final bool busy;
  final ValueChanged<String> onNavigate;
  final VoidCallback onRefresh, onSuggest;
  bool get canSuggest =>
      service.canManage &&
      !answer.refused &&
      !answer.private &&
      answer.sources.isNotEmpty &&
      !answer.sources.any(
        (s) => [
          'product:',
          'payment:',
          'delivery:',
          'personal:',
        ].any(s.startsWith),
      );
  @override
  Widget build(BuildContext context) {
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    final route = assistantActionRoute(
      assistantIntent(question),
      service.scope.permissions,
    );
    final cards = answer.sources.any((s) => s.startsWith('product:'))
        ? service.productCards(answer.sources)
        : const <Map<String, String>>[];
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Container(
              constraints: const BoxConstraints(maxWidth: 560),
              margin: const EdgeInsetsDirectional.only(start: 28),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xff174d7b),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Text(
                question,
                style: const TextStyle(color: Colors.white, fontSize: 15),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: answer.refused
                  ? const Color(0xfffff5e7)
                  : const Color(0xfff3f8fc),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xffd8e4ed)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.smart_toy_outlined,
                      size: 18,
                      color: Color(0xff174d7b),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        arabic ? 'المساعد المحلي' : 'Local assistant',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: Color(0xff173e67),
                        ),
                      ),
                    ),
                    if (answer.private)
                      Tooltip(
                        message: arabic ? 'إجابة خاصة بحسابك' : 'Private to your account',
                        child: Icon(Icons.lock_outline, size: 18),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Semantics(
                  container: true,
                  label: answer.text,
                  child: ExcludeSemantics(
                    child: SelectableText(
                      answer.text,
                      style: const TextStyle(
                        color: Color(0xff172f42),
                        height: 1.6,
                      ),
                    ),
                  ),
                ),
                if (answer.private)
                  Text(arabic ? 'إجابة خاصة بحسابك؛ لا تُشارك مع الآخرين.' : 'This answer is private to your account.'),
                for (final product in cards)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.inventory_2_outlined),
                    title: Text(product['title']!),
                    subtitle: Text(product['sku']!),
                    trailing: const Icon(Icons.open_in_new),
                    onTap: busy ? null : () => onNavigate(product['path']!),
                  ),
                if (assistantIntent(question) == AssistantIntent.handoff)
                  TextButton.icon(
                    onPressed: busy || !service.valid
                        ? null
                        : () => openInAppMessages(context),
                    icon: const Icon(Icons.support_agent),
                    label: Text(arabic ? 'مراسلة خدمة العملاء' : 'Message customer care'),
                  ),
                if (!answer.refused && route != null)
                  TextButton.icon(
                    icon: const Icon(Icons.open_in_new),
                    label: Text(
                      assistantIntent(question) == AssistantIntent.approval
                          ? (arabic ? 'فتح الموافقات للمراجعة' : 'Review approvals')
                          : (arabic ? 'فتح الشاشة المختصة' : 'Open related page'),
                    ),
                    onPressed: busy ? null : () => onNavigate(route),
                  ),
                if (answer.sources.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      arabic
                          ? 'المصدر: ${answer.sources.map((s) => assistantSourceCaption(s, true)).toSet().join(' • ')}'
                          : 'Source: ${answer.sources.map((s) => assistantSourceCaption(s, false)).toSet().join(' • ')}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xff40576a),
                      ),
                    ),
                  ),
                const SizedBox(height: 6),
                Text(
                  arabic ? 'لقطة وقت السؤال؛ حدّث لقراءة التغييرات.' : 'Snapshot from question time; refresh to see changes.',
                  style: TextStyle(fontSize: 11, color: Color(0xff40576a)),
                ),
                Wrap(
                  spacing: 4,
                  children: [
                    TextButton.icon(
                      onPressed: busy ? null : onRefresh,
                      icon: const Icon(Icons.refresh, size: 17),
                      label: Text(arabic ? 'تحديث' : 'Refresh'),
                    ),
                    TextButton.icon(
                      onPressed: busy || !service.valid
                          ? null
                          : () async {
                              // Explicit copying only. Private replies are never copied automatically.
                              await Clipboard.setData(
                                ClipboardData(text: answer.text),
                              );
                              if (context.mounted) {
                                showAutoSnack(context, arabic
                                          ? 'نُسخت الإجابة باختيارك؛ راعِ الخصوصية عند مشاركتها.'
                                          : 'Copied by your choice. Protect private data when sharing.',);
                              }
                            },
                      icon: const Icon(Icons.copy_outlined, size: 17),
                      label: Text(arabic ? 'نسخ' : 'Copy'),
                    ),
                    if (canSuggest)
                      TextButton(
                        onPressed: busy ? null : onSuggest,
                        child: Text(arabic ? 'اقتراح للمراجعة' : 'Suggest for review'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

String assistantSourceCaption(String id, bool arabic) {
  if (id.startsWith('product:')) return arabic ? 'كتالوج المتجر' : 'Store catalog';
  if (id.startsWith('personal:')) return arabic ? 'بيانات حسابك' : 'Account data';
  if (id.startsWith('payment:')) return arabic ? 'طرق الدفع المنشورة' : 'Published payment methods';
  if (id.startsWith('delivery:')) return arabic ? 'إعدادات التوصيل' : 'Delivery settings';
  if (id.startsWith('guide:')) return arabic ? 'دليل الاستخدام' : 'Help guide';
  return arabic ? 'معرفة معتمدة' : 'Approved knowledge';
}

void openInAppMessages(BuildContext context, {bool support = true}) {
  final router = GoRouter.of(context);
  Navigator.pop(context);
  router.push(support ? '/messages?support=1' : '/messages');
}
