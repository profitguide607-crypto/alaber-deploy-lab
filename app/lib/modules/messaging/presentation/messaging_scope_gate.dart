import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/routing/app_preferences.dart';
import '../../../core/session/session_providers.dart';
import '../../../core/widgets/company_scope_picker.dart';
import '../../../features/catalog/catalog_repository.dart';
import '../infrastructure/messaging_provider.dart';
import '../../assistant/chat_engine/presentation/chat_guest_gate.dart';
import '../../assistant/presentation/local_assistant_chat.dart';

/// Selecting a company changes context only; it never grants membership.
class MessagingScopeGate extends ConsumerWidget {
  const MessagingScopeGate({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actor = ref.watch(sessionProvider).asData?.value;
    if (actor?.isGuest == true) return const ChatGuestGate();
    if (actor == null) {
      return const Center(child: Text('سجّل الدخول لفتح المحادثات.'));
    }
    final rows = ref.watch(companiesProvider);
    return rows.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) =>
          const Center(child: Text('تعذر تحميل الشركات المتاحة للمحادثات.')),
      data: (companies) {
        final allowed = companies
            .where(
              (c) =>
                  actor.isActive &&
                  !actor.mustChangePassword &&
                  actor.hasPermissionFor(c.id, 'screen:chat') &&
                  actor.hasPermissionFor(c.id, 'catalog:read'),
            )
            .toList();
        final selected = ref.watch(selectedCompanyProvider);
        if (allowed.isEmpty) {
          // R146: a registered customer without a chat-permitted company is
          // never hard-blocked — the assistant/support chat stays reachable
          // from their account while company messaging awaits enrolment.
          return const _PersonalChatFallback();
        }
        if (allowed.any((c) => c.id == selected)) {
          // B8: الشركة المختارة مخوّلة — لا رسالة صيانة صامتة؛
          // زر إعادة المحاولة يعيد تهيئة صندوق الرسائل فوراً.
          return const _InboxRetry();
        }
        return Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text('اختر شركة مخوّلة لهذا الحساب لفتح المحادثات.'),
              const SizedBox(height: 12),
              CompanyScopePicker(
                companies: allowed,
                selected: null,
                onChanged: (id) {
                  final live = ref.read(sessionProvider).asData?.value;
                  final current = ref.read(companiesProvider).asData?.value;
                  if (id == null ||
                      !identical(live, actor) ||
                      !actor.isActive ||
                      actor.mustChangePassword ||
                      !actor.hasPermissionFor(id, 'screen:chat') ||
                      !actor.hasPermissionFor(id, 'catalog:read') ||
                      current?.any((c) => c.id == id) != true) {
                    return;
                  }
                  ref.read(selectedWarehouseProvider.notifier).select(null);
                  ref.read(selectedCompanyProvider.notifier).select(id);
                },
              ),
            ],
          ),
        );
      },
    );
  }
}


/// R146: personal fallback when no company grants chat permission yet.
/// Keeps the customer's own assistant/support chat available; it never grants
/// company messaging membership.
class _PersonalChatFallback extends StatelessWidget {
  const _PersonalChatFallback();
  @override
  Widget build(BuildContext context) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('محادثات الشركة تُفتح بعد ربط حسابك بشركة مخوّلة.'),
            const SizedBox(height: 12),
            FilledButton.icon(
              key: const Key('personal-chat-fallback-open'),
              onPressed: () => openLocalAssistant(context),
              icon: const Icon(Icons.smart_toy_outlined),
              label: const Text('محادثة المساعد والدعم'),
            ),
          ],
        ),
      );
}

/// B8: بديل رسالة «غير متاحة/تحت الصيانة» الصامتة — زر إعادة تهيئة صريح.
class _InboxRetry extends ConsumerWidget {
  const _InboxRetry();
  @override
  Widget build(BuildContext context, WidgetRef ref) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('تعذر فتح صندوق الرسائل الآن.'),
            const SizedBox(height: 12),
            FilledButton.icon(
              key: const Key('messaging-inbox-retry'),
              onPressed: () => ref.invalidate(messagingProvider),
              icon: const Icon(Icons.refresh),
              label: const Text('إعادة المحاولة'),
            ),
          ],
        ),
      );
}
