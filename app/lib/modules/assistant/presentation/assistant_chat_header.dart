import 'package:flutter/material.dart';

import '../domain/assistant_intent.dart';
import '../domain/assistant_context.dart';
import 'assistant_avatar.dart';
import 'assistant_persona_option.dart';

class AssistantChatHeader extends StatelessWidget {
  const AssistantChatHeader({
    required this.persona,
    required this.expression,
    required this.arabic,
    required this.disabled,
    required this.onChat,
    required this.onPreferences,
    required this.onClear,
    required this.onClose,
    super.key,
  });

  final AssistantPersona persona;
  final AssistantExpression expression;
  final bool arabic, disabled;
  final VoidCallback onChat, onPreferences, onClear, onClose;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 380;
    return Row(
      children: [
        AssistantAvatar(persona: persona, expression: expression, size: 36),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                arabic ? 'مساعدك الذكي' : 'Smart assistant',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              Text(
                assistantPersonaTitle(persona, arabic),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ],
          ),
        ),
        if (wide)
          OutlinedButton.icon(
            onPressed: disabled ? null : onChat,
            icon: const Icon(Icons.forum_outlined, size: 18),
            label: Text(arabic ? 'الدردشة' : 'Chat'),
          )
        else
          IconButton(
            tooltip: arabic ? 'فتح الدردشة' : 'Open chat',
            onPressed: disabled ? null : onChat,
            icon: const Icon(Icons.forum_outlined),
          ),
        IconButton(
          tooltip: arabic ? 'تفضيلات الجلسة' : 'Session preferences',
          onPressed: disabled ? null : onPreferences,
          icon: const Icon(Icons.tune, size: 20),
        ),
        IconButton(
          tooltip: arabic ? 'مسح العرض' : 'Clear view',
          onPressed: disabled ? null : onClear,
          icon: const Icon(Icons.delete_outline, size: 20),
        ),
        IconButton(
          tooltip: arabic ? 'إغلاق' : 'Close',
          onPressed: onClose,
          icon: const Icon(Icons.close, size: 20),
        ),
      ],
    );
  }
}

class AssistantWelcome extends StatelessWidget {
  const AssistantWelcome({
    required this.persona,
    required this.arabic,
    required this.greetingName,
    required this.screenLabel,
    super.key,
  });

  final AssistantPersona persona;
  final bool arabic;
  final String greetingName, screenLabel;

  @override
  Widget build(BuildContext context) {
    final description = assistantPersonaDescription(persona, arabic);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
      child: Column(
        children: [
          AssistantAvatar(persona: persona, size: 54),
          const SizedBox(height: 10),
          Text(
            arabic
                ? 'مرحبًا${greetingName.isEmpty ? '' : ' $greetingName'}'
                : 'Welcome${greetingName.isEmpty ? '' : ' $greetingName'}',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 19),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            arabic ? 'كيف أساعدك في $screenLabel؟' : 'How can I help with $screenLabel?',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            description,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelMedium,
          ),
          const SizedBox(height: 6),
          Text(
            arabic
                ? 'اختر اقتراحًا أو اكتب سؤالك.'
                : 'Choose a prompt or type your question.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

String assistantScreenTitle(AssistantScreen screen, bool arabic) => arabic
    ? assistantScreenLabel(screen)
    : switch (screen) {
        AssistantScreen.store => 'Store',
        AssistantScreen.product => 'Product details',
        AssistantScreen.cart => 'Cart',
        AssistantScreen.orders => 'Orders',
        AssistantScreen.payment => 'Payments',
        AssistantScreen.inventory => 'Inventory',
        AssistantScreen.purchasing => 'Purchasing',
        AssistantScreen.reports => 'Reports',
        AssistantScreen.knowledge => 'Assistant knowledge',
        AssistantScreen.backup => 'Backup and restore',
        AssistantScreen.account => 'My account',
        AssistantScreen.messaging => 'Messages',
        AssistantScreen.approvals => 'Order approvals',
        AssistantScreen.routing => 'Fulfilment and shipping',
        AssistantScreen.collections => 'Collections',
        AssistantScreen.customers => 'Customers',
      };
