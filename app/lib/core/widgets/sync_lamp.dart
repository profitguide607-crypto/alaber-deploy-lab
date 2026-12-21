import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/local_database.dart';
import '../localization/app_strings.dart';
import '../sync/sync_providers.dart';

enum SyncLampState { unavailable, offline, failed, running, pending, current }

SyncLampState syncLampState({
  required bool ready,
  required bool network,
  required bool failed,
  required bool running,
  required int pending,
  bool confirmed = true,
}) => !ready
    ? SyncLampState.unavailable
    : !network
    ? SyncLampState.offline
    : failed
    ? SyncLampState.failed
    : running
    ? SyncLampState.running
    : pending > 0
    ? SyncLampState.pending
    : confirmed
    ? SyncLampState.current
    : SyncLampState.unavailable;

Color syncLampColor(SyncLampState state) => switch (state) {
  SyncLampState.unavailable => Colors.grey,
  SyncLampState.offline => Colors.brown,
  SyncLampState.failed => Colors.red,
  SyncLampState.running => Colors.blue,
  SyncLampState.pending => Colors.orange,
  SyncLampState.current => Colors.green,
};

/// A passive view of the existing sync runtime. It does not initiate requests.
class SyncLamp extends ConsumerWidget {
  const SyncLamp({super.key, this.size = 15});
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.exists(syncRuntimeProvider)) return const SizedBox.shrink();
    final runtime = ref.watch(syncRuntimeProvider);
    final db = ref.watch(localDatabaseProvider).asData?.value;
    final ar = context.strings.isArabic;
    return ListenableBuilder(
      listenable: runtime,
      builder: (context, _) {
        final available =
            db != null &&
            !db.isClosed &&
            !db.isMaintenanceActive &&
            !db.requiresRestoreReview;
        final state = syncLampState(
          ready: available,
          network: runtime.networkAllowed,
          failed: runtime.lastError != null,
          running: runtime.isRunning,
          pending: available
              ? db.pendingSyncCount() + db.unresolvedConflictCount()
              : 0,
          confirmed: runtime.lastResult?.pullAcknowledged == true,
        );
        final label = switch (state) {
          SyncLampState.unavailable =>
            ar ? 'المزامنة غير مؤكدة' : 'Sync not verified',
          SyncLampState.offline => ar ? 'المزامنة متوقفة' : 'Sync paused',
          SyncLampState.failed => ar ? 'تعذرت المزامنة' : 'Sync failed',
          SyncLampState.running => ar ? 'المزامنة جارية' : 'Sync running',
          SyncLampState.pending =>
            ar ? 'عمليات أو تعارضات معلّقة' : 'Pending changes or conflicts',
          SyncLampState.current => ar ? 'تأكد جلب البيانات' : 'Pull confirmed',
        };
        return Semantics(
          label: label,
          child: Center(
            widthFactor: 1,
            child: Container(
              key: ValueKey(state),
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: syncLampColor(state),
                shape: BoxShape.circle,
                border: Border.all(
                  color: Theme.of(context).colorScheme.onSurface,
                  width: 1.2,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
