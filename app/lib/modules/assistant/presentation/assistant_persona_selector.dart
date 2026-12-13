import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/assistant_intent.dart';
import '../infrastructure/assistant_appearance_store.dart';
import 'assistant_persona_option.dart';
import 'package:app/core/widgets/status_snack.dart';

class AssistantPersonaSelector extends ConsumerWidget {
  const AssistantPersonaSelector({
    required this.persona,
    required this.disabled,
    required this.onChanged,
    super.key,
  });
  final AssistantPersona persona;
  final bool disabled;
  final ValueChanged<AssistantPersona> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scope = ref.watch(assistantAppearanceScopeProvider);
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    return DropdownButtonFormField<AssistantPersona>(
      key: ValueKey('assistant-persona-${persona.name}'),
      initialValue: persona,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: arabic ? 'نوع المساعد' : 'Assistant style',
        isDense: true,
        prefixIcon: const Icon(Icons.auto_awesome_outlined),
      ),
      selectedItemBuilder: (context) => [
        for (final p in AssistantPersona.values)
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            // R151: الطوي يعرض العنوان فقط (سطر واحد) — الوصف لا يُرسم
            // خارج حدود الحقل فوق سطر الحالة.
            child: AssistantPersonaOption(
              persona: p,
              arabic: arabic,
              compact: true,
            ),
          ),
      ],
      items: [
        for (final p in AssistantPersona.values)
          DropdownMenuItem(
            value: p,
            child: AssistantPersonaOption(persona: p, arabic: arabic),
          ),
      ],
      onChanged: disabled
          ? null
          : (next) {
              if (next == null) return;
              final value = ref
                  .read(assistantAppearanceProvider)
                  .copyWith(persona: next);
              final saved = ref
                  .read(assistantAppearanceProvider.notifier)
                  .saveFor(scope, value);
              if (saved) {
                onChanged(next);
              } else {
                showAutoSnack(context, arabic
                          ? 'تعذر حفظ اختيارك الآن. حاول مجددًا.'
                          : 'Could not save your choice. Try again.',);
              }
            },
    );
  }
}
