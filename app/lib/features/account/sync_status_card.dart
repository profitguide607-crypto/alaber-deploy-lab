import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/sync/sync_providers.dart';

/// R177: بطاقة حالة المزامنة الحية في شاشة الإعدادات — الوضع الفعلي،
/// حالة آخر تشغيل، عدد العمليات المعلّقة، وعدد التعارضات غير المحلولة.
/// تُعاد بناءها تلقائياً عند كل انتهاء تشغيل مزامنة (notifyListeners).
class SyncStatusCard extends ConsumerWidget {
  const SyncStatusCard({super.key});

  String _modeLabel(NetworkMode mode, bool ar) => switch (mode) {
    NetworkMode.onlineOnly =>
      ar ? 'أونلاين فقط (السيرفر مصدر الحقيقة)' : 'Online only (server truth)',
    NetworkMode.hybrid =>
      ar ? 'هجين (محلي أولاً مع مزامنة)' : 'Hybrid (offline-first + sync)',
    NetworkMode.offline => ar ? 'أوفلاين (بلا شبكة)' : 'Offline (no network)',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    final settings = ref.watch(networkSettingsProvider);
    final runtime = ref.watch(syncRuntimeProvider);
    final database = ref.watch(localDatabaseProvider).asData?.value;
    return ListenableBuilder(
      listenable: runtime,
      builder: (context, _) {
        final pending = database?.pendingSyncCount();
        final conflicts = database?.unresolvedConflictCount();
        final theme = Theme.of(context);
        final active = runtime.networkAllowed;
        return Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      runtime.isRunning
                          ? Icons.sync_outlined
                          : active &&
                                runtime.lastResult?.pullAcknowledged == true &&
                                runtime.lastError == null
                          ? Icons.cloud_done_outlined
                          : Icons.cloud_off_outlined,
                      size: 28,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _modeLabel(settings.mode, ar),
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (runtime.isRunning)
                      const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  runtime.lastRunAt == null
                      ? (ar
                            ? 'لم تُشغَّل المزامنة بعد.'
                            : 'Sync has not run yet.')
                      : (ar
                            ? 'آخر محاولة: ${runtime.lastRunAt!.toLocal()}'
                                  '${runtime.lastError == null ? '' : ' — بانتظار إعادة المحاولة'}'
                            : 'Last attempt: ${runtime.lastRunAt!.toLocal()}'
                                  '${runtime.lastError == null ? '' : ' — retry pending'}'),
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 4),
                Text(
                  ar
                      ? 'عمليات معلّقة: ${pending ?? '—'} · تعارضات غير محلولة: ${conflicts ?? '—'}'
                      : 'Pending ops: ${pending ?? '—'} · Unresolved conflicts: ${conflicts ?? '—'}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
