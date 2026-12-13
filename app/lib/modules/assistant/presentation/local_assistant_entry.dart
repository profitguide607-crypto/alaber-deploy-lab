import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../infrastructure/local_assistant_service.dart';
import 'local_assistant_chat.dart';
import 'assistant_avatar.dart';
import 'assistant_floating_dock.dart';
import '../infrastructure/assistant_appearance_store.dart';

/// Single active path: the legacy overlay delegates here, never two FABs.
class LocalAssistantOverlay extends ConsumerWidget {
  const LocalAssistantOverlay({
    required this.child,
    required this.showFloating,
    super.key,
  });
  final Widget child;
  final bool showFloating;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final service = ref.watch(localAssistantServiceProvider).asData?.value;
    if (service == null ||
        !service.valid ||
        !service.settings.enabled ||
        !service.settings.floating ||
        !showFloating) {
      return child;
    }
    final appearance = ref.watch(assistantAppearanceProvider);
    return AssistantFloatingOverlay(
      tooltip: Localizations.localeOf(context).languageCode == 'ar'
          ? 'مساعدك الذكي'
          : 'Smart assistant',
      onOpen: () {
        if (service.valid) openLocalAssistant(context);
      },
      avatar: AssistantAvatar(persona: appearance.persona, size: 42),
      child: child,
    );
  }
}

class LocalAssistantHeaderEntry extends ConsumerWidget {
  const LocalAssistantHeaderEntry({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final service = ref.watch(localAssistantServiceProvider).asData?.value;
    return IconButton(
      tooltip: 'مساعدك الذكي',
      constraints: const BoxConstraints.tightFor(width: 44, height: 44),
      onPressed: service == null || !service.valid || !service.settings.enabled
          ? null
          : () {
              if (service.valid) openLocalAssistant(context);
            },
      icon: AssistantAvatar(
        persona: ref.watch(assistantAppearanceProvider).persona,
        size: 30,
      ),
    );
  }
}
