import '../../core/widgets/header_tools.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/localization/app_strings.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import 'auth_repository.dart';
import 'package:app/core/widgets/status_snack.dart';

class SessionsScreen extends ConsumerStatefulWidget {
  const SessionsScreen({super.key});

  @override
  ConsumerState<SessionsScreen> createState() => _SessionsScreenState();
}

class _SessionsScreenState extends ConsumerState<SessionsScreen> {
  String? _revokingFamilyId;

  @override
  Widget build(BuildContext context) {
    final sessions = ref.watch(activeSessionsProvider);
    final session = ref.watch(sessionProvider).asData?.value;
    final localOrOffline =
        session?.isLocalOnly == true ||
        !ref.watch(networkSettingsProvider).allowsNetwork;
    return Scaffold(
      appBar: AppBar(
        actions: const [HeaderTools()],
        title: Text(context.strings.sessionManagement),
      ),
      body: localOrOffline
          ? ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.phone_android_outlined),
                    title: Text(
                      Localizations.localeOf(context).languageCode == 'ar'
                          ? 'جلسة هذا الجهاز'
                          : 'This device session',
                    ),
                    subtitle: Text(
                      '${session?.displayName ?? session?.email ?? (Localizations.localeOf(context).languageCode == 'ar' ? 'المستخدم الحالي' : 'Current user')}\n'
                      '${session?.email ?? ''}\n'
                      '${Localizations.localeOf(context).languageCode == 'ar' ? 'نشطة على هذا الجهاز' : 'Active on this device'}',
                    ),
                    isThreeLine: true,
                    trailing: const Icon(Icons.check_circle_outline),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  Localizations.localeOf(context).languageCode == 'ar'
                      ? 'هذه بيانات الجلسة المحلية الحالية. إدارة جلسات الأجهزة الأخرى وإنهاؤها تتطلب حساباً سحابياً واتصالاً بالسيرفر.'
                      : 'This is the current local session. Managing or revoking sessions on other devices requires a cloud account and server connection.',
                  textAlign: TextAlign.start,
                ),
              ],
            )
          : sessions.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => Center(
                child: TextButton.icon(
                  onPressed: () => ref.invalidate(activeSessionsProvider),
                  icon: const Icon(Icons.refresh),
                  label: Text(context.strings.retry),
                ),
              ),
              data: (items) => RefreshIndicator(
                onRefresh: () async {
                  await ref
                      .refresh(activeSessionsProvider.future)
                      .then<void>((_) {});
                },
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (items.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Center(
                          child: Text(context.strings.noActiveSessions),
                        ),
                      ),
                    for (final session in items)
                      Card(
                        child: ListTile(
                          leading: Icon(
                            session.isCurrent
                                ? Icons.phone_android_outlined
                                : Icons.devices_outlined,
                          ),
                          title: Text(
                            session.isCurrent
                                ? context.strings.currentSession
                                : context.strings.otherSession,
                          ),
                          subtitle: Text(
                            '${context.strings.sessionStarted}: ${_formatDate(session.startedAt)}\n'
                            '${context.strings.sessionExpires}: ${_formatDate(session.expiresAt)}',
                          ),
                          isThreeLine: true,
                          trailing: session.isCurrent
                              ? const Icon(Icons.check_circle_outline)
                              : IconButton(
                                  tooltip: context.strings.revokeSession,
                                  onPressed: _revokingFamilyId == null
                                      ? () => _revoke(context, session)
                                      : null,
                                  icon: _revokingFamilyId == session.familyId
                                      ? const SizedBox.square(
                                          dimension: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(Icons.logout),
                                ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
    );
  }

  Future<void> _revoke(BuildContext context, AuthSession session) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.strings.revokeSession),
        content: Text(context.strings.confirmRevokeSession),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(context.strings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(context.strings.revokeSession),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    if (_revokingFamilyId != null) return;
    setState(() => _revokingFamilyId = session.familyId);
    try {
      await ref.read(authRepositoryProvider).revokeSession(session.familyId);
      ref.invalidate(activeSessionsProvider);
      if (context.mounted) {
        showAutoSnack(context, context.strings.sessionRevoked);
      }
    } catch (_) {
      if (context.mounted) {
        showAutoSnack(context, context.strings.networkError);
      }
    } finally {
      if (mounted) setState(() => _revokingFamilyId = null);
    }
  }

  String _formatDate(String value) {
    final date = DateTime.tryParse(value)?.toLocal();
    if (date == null) return value;
    String two(int number) => number.toString().padLeft(2, '0');
    return '${date.year}-${two(date.month)}-${two(date.day)} '
        '${two(date.hour)}:${two(date.minute)}';
  }
}
