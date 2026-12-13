import 'package:flutter/material.dart';

import '../domain/assistant_intent.dart';
import 'assistant_avatar.dart';

String assistantPersonaTitle(AssistantPersona persona, bool arabic) =>
    arabic
        ? assistantPersonaLabel(persona)
        : switch (persona) {
            AssistantPersona.sales => 'Sales guide',
            AssistantPersona.customerService => 'Customer care',
            AssistantPersona.personal => 'Personal guide',
            AssistantPersona.merchant => 'Merchant insights',
          };

String assistantPersonaDescription(AssistantPersona persona, bool arabic) =>
    arabic
        ? switch (persona) {
            AssistantPersona.sales => 'المنتجات والشراء',
            AssistantPersona.customerService => 'الأسئلة وخدمة العملاء',
            AssistantPersona.personal => 'إرشاد واكتشاف',
            AssistantPersona.merchant => 'إدارة المتجر ومعلوماته',
          }
        : switch (persona) {
            AssistantPersona.sales => 'Products and shopping',
            AssistantPersona.customerService => 'Questions and support',
            AssistantPersona.personal => 'Discovery and guidance',
            AssistantPersona.merchant => 'Store information',
          };

class AssistantPersonaOption extends StatelessWidget {
  const AssistantPersonaOption({
    required this.persona,
    required this.arabic,
    this.selected = false,
    this.compact = false,
    super.key,
  });

  final AssistantPersona persona;
  final bool arabic;
  final bool selected;

  /// R151: الحالة المطوية (شريط الاختيار) تعرض العنوان فقط. الصف الكامل
  /// بسطرين كان يفيض عن حقل الاختيار الكثيف فيرسم وصف النوع فوق سطر
  /// الحالة «أسأل عن متجرك…» تحته — تراكب مؤكد في لقطة جهاز حقيقي.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (compact) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AssistantAvatar(persona: persona, size: 24),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              assistantPersonaTitle(persona, arabic),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AssistantAvatar(persona: persona, size: 30),
        const SizedBox(width: 8),
        Flexible(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                assistantPersonaTitle(persona, arabic),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              Text(
                assistantPersonaDescription(persona, arabic),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, color: colors.onSurfaceVariant),
              ),
            ],
          ),
        ),
        if (selected) ...[
          const SizedBox(width: 4),
          Icon(Icons.check_circle, size: 18, color: colors.primary),
        ],
      ],
    );
  }
}
