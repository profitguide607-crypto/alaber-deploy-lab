import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../../core/sync/sync_providers.dart';
import 'connect_repository.dart';
import 'connect_chat_sheet.dart';
import '../../modules/assistant/infrastructure/local_assistant_service.dart';
import '../../modules/assistant/presentation/assistant_glyph.dart';
import '../../modules/assistant/presentation/local_assistant_entry.dart';
import 'package:app/core/widgets/status_snack.dart';

/// Reuses the existing company assistant; never invents an AI response offline.
class ConnectHeaderButton extends ConsumerWidget {
  const ConnectHeaderButton({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final local = ref.watch(localAssistantServiceProvider).asData?.value;
    if (local != null && local.valid && local.settings.enabled) {
      return const LocalAssistantHeaderEntry();
    }
    final user = ref.watch(sessionProvider).asData?.value;
    final company = ref.watch(selectedCompanyProvider);
    final status = company == null || !ref.exists(syncRuntimeProvider)
        ? null
        : ref.watch(connectStatusProvider(company)).asData?.value;
    final available =
        user != null &&
        user.isActive &&
        !user.mustChangePassword &&
        company != null &&
        status != null &&
        status.merchantId == company &&
        status.assistantEnabled &&
        (status.features.isEmpty || status.featureEnabled('assistant'));
    return IconButton(
      tooltip: 'المساعد الذكي',
      constraints: const BoxConstraints.tightFor(width: 44, height: 44),
      icon: AssistantGlyph(
        key: const Key('connect-assistant-glyph'),
        kind: AssistantGlyphKind.headset,
        size: 22,
        color: Theme.of(context).colorScheme.onSurface,
      ),
      onPressed: () {
        // A retained header callback cannot open another session's assistant.
        if (company != ref.read(selectedCompanyProvider) ||
            !identical(user, ref.read(sessionProvider).asData?.value)) {
          return;
        }
        if (!available) {
          showAutoSnack(context, 'المساعد غير مفعّل لهذه الشركة حاليًا. إعداداته متاحة للمسؤول ضمن الاتصال الذكي.',);
          return;
        }
        showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (_) => ConnectChatSheet(
            merchantId: company,
            assistantName: status.assistantName,
            screenName: 'HomeScreen',
            customerId: user.id,
            whatsappNumber: status.whatsappNumber,
            welcomeMessage:
                status.knowledge['welcomeMessage']?.toString() ?? '',
          ),
        );
      },
    );
  }
}
