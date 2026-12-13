import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../../core/routing/app_preferences.dart';
import '../../../../core/session/session_providers.dart';
import '../../../../core/database/local_database.dart';
import '../../../messaging/infrastructure/messaging_provider.dart';
import 'package:app/core/widgets/status_snack.dart';

/// Requires both saved guest credentials and the current authenticated account.
/// A number or a chat statement of payment never authorizes this operation.
class ChatGuestLink extends ConsumerStatefulWidget {
  const ChatGuestLink({super.key});
  @override
  ConsumerState<ChatGuestLink> createState() => _ChatGuestLinkState();
}

class _ChatGuestLinkState extends ConsumerState<ChatGuestLink> {
  bool busy = false;
  Future<void> link() async {
    if (busy) return;
    final user = ref.read(sessionProvider).asData?.value;
    final company = ref.read(selectedCompanyProvider);
    final settings = ref.read(networkSettingsProvider);
    if (user == null ||
        user.isGuest ||
        user.isLocalOnly ||
        company == null ||
        !settings.allowsNetwork) {
      return;
    }
    bool current() =>
        mounted &&
        identical(user, ref.read(sessionProvider).asData?.value) &&
        company == ref.read(selectedCompanyProvider) &&
        settings.effectiveApiBaseUrl ==
            ref.read(networkSettingsProvider).effectiveApiBaseUrl &&
        ref.read(networkSettingsProvider).allowsNetwork &&
        ref.read(localDatabaseProvider).asData?.value.isMaintenanceActive !=
            true &&
        ref.read(localDatabaseProvider).asData?.value.requiresRestoreReview !=
            true;
    setState(() => busy = true);
    try {
      const storage = FlutterSecureStorage();
      final raw = await storage.read(key: 'chat-guest-$company');
      if (!mounted || !current()) return;
      if (raw == null) throw StateError('no_guest_session');
      final guest = jsonDecode(raw) as Map<String, dynamic>;
      if (guest['base'] != settings.effectiveApiBaseUrl ||
          guest['company'] != company ||
          guest['access_token'] is! String ||
          (guest['expires_at'] as num) <=
              DateTime.now().millisecondsSinceEpoch) {
        throw StateError('guest_session_invalid');
      }
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('ربط سجل دردشة الزائر'),
          content: const Text(
            'سيمنح حسابك الحالي الوصول إلى محادثات جلسة الزائر المحفوظة على هذا الجهاز، وتُلغى جلسة الزائر. لن تتغير أسماء مؤلفي الرسائل ولن تُحذف. يتحقق السيرفر من عملية شراء مسددة فعلًا؛ لا يكفي ادعاء الدفع في المحادثة.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('تحقق واربط السجل'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true || !current()) return;
      final result = await ref
          .read(dioProvider)
          .post<dynamic>(
            '/companies/${Uri.encodeComponent(company)}/chat-identity/merge',
            data: {'guest_token': guest['access_token']},
          );
      if (!mounted || !current()) return;
      if (result.data is! Map || result.data['linked'] != true) {
        throw StateError('link_not_confirmed');
      }
      await storage.delete(key: 'chat-guest-$company');
      if (!mounted || !current()) return;
      ref.invalidate(messagingProvider);
      showAutoSnack(context, 'رُبط السجل بعد تحقق السيرفر. الرسائل الأصلية محفوظة.');
    } catch (_) {
      if (mounted && current()) {
        showAutoSnack(context, 'لم يكتمل الربط. يلزم حساب متصل وجلسة زائر صالحة وشراء مسدد ومثبت لدى السيرفر؛ لم يُحذف السجل.',);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(sessionProvider).asData?.value;
    if (user == null || user.isGuest || user.isLocalOnly) {
      return const SizedBox.shrink();
    }
    return IconButton(
      tooltip: 'ربط سجل الزائر بعد شراء مثبت',
      onPressed: busy ? null : link,
      icon: const Icon(Icons.link),
    );
  }
}
