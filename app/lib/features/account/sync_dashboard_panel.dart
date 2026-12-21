import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import 'sync_status_card.dart';

final _serverOverview = FutureProvider.autoDispose<_ServerOverview>((
  ref,
) async {
  final settings = ref.watch(networkSettingsProvider);
  final actor = ref.watch(sessionProvider).asData?.value;
  final company = ref.watch(selectedCompanyProvider);
  final database = ref.watch(localDatabaseProvider).asData?.value;
  final deviceId = database?.deviceId();
  if (!settings.allowsNetwork || database?.requiresRestoreReview == true) {
    return const _ServerOverview();
  }
  final client = ref.watch(dioProvider);
  final cancel = CancelToken();
  ref.onDispose(() => cancel.cancel());
  final health = (await client.get<Map<String, dynamic>>(
    '/health',
    cancelToken: cancel,
  )).data;
  final status = health?['status'];
  final service = health?['service'];
  if (actor == null ||
      actor.isLocalOnly ||
      company == null ||
      actor.companyRoles[company]?.permissions.contains('companies:manage') !=
          true ||
      !ref.mounted) {
    return _ServerOverview(
      service: service?.toString(),
      health: status?.toString(),
    );
  }
  try {
    final rows = (await client.get<List<dynamic>>(
      '/devices',
      queryParameters: {'programId': settings.programId},
      cancelToken: cancel,
    )).data;
    if (rows == null) {
      return _ServerOverview(
        service: service?.toString(),
        health: status?.toString(),
      );
    }
    final active = rows
        .whereType<Map>()
        .where(
          (row) => row['companyId'] == company && row['status'] == 'active',
        )
        .toList();
    final now = DateTime.now().toUtc();
    final recent = active.where((row) {
      final seen = DateTime.tryParse('${row['lastSeenAt']}');
      if (seen == null) return false;
      final age = now.difference(seen);
      return !age.isNegative && age <= const Duration(minutes: 2);
    }).length;
    return _ServerOverview(
      service: service?.toString(),
      health: status?.toString(),
      registered: active.length,
      recent: recent,
      thisDevice:
          deviceId != null && active.any((row) => row['deviceId'] == deviceId),
    );
  } on DioException {
    return _ServerOverview(
      service: service?.toString(),
      health: status?.toString(),
    );
  }
});

class _ServerOverview {
  const _ServerOverview({
    this.service,
    this.health,
    this.registered,
    this.recent,
    this.thisDevice,
  });
  final String? service;
  final String? health;
  final int? registered;
  final int? recent;
  final bool? thisDevice;
}

class SyncDashboardPanel extends ConsumerStatefulWidget {
  const SyncDashboardPanel({super.key});
  @override
  ConsumerState<SyncDashboardPanel> createState() => _SyncDashboardPanelState();
}

class _SyncDashboardPanelState extends ConsumerState<SyncDashboardPanel> {
  Timer? _refresh;
  @override
  void initState() {
    super.initState();
    _refresh = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) ref.invalidate(_serverOverview);
    });
  }

  @override
  void dispose() {
    _refresh?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    final settings = ref.watch(networkSettingsProvider);
    final overview = ref.watch(_serverOverview);
    final data = overview.asData?.value;
    final health = data?.health;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Card(
          child: Column(
            children: [
              ListTile(
                leading: Icon(
                  health == 'ok'
                      ? Icons.cloud_done_outlined
                      : Icons.cloud_outlined,
                ),
                title: Text(data?.service ?? (ar ? 'الخادم' : 'Server')),
                subtitle: Text(
                  settings.effectiveApiBaseUrl,
                  textDirection: TextDirection.ltr,
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.refresh),
                  tooltip: ar ? 'تحديث حالة الخادم' : 'Refresh server status',
                  onPressed: () => ref.invalidate(_serverOverview),
                ),
              ),
              if (overview.isLoading) const LinearProgressIndicator(),
              ListTile(
                title: Text(ar ? 'حالة الخادم' : 'Server health'),
                trailing: Text(
                  health == 'ok'
                      ? (ar ? 'يستجيب' : 'Responding')
                      : health != null
                      ? (ar ? 'خدمة متأثرة' : 'Degraded')
                      : overview.hasError
                      ? (ar ? 'تعذر الاتصال' : 'Unavailable')
                      : '—',
                ),
              ),
              ListTile(
                title: Text(
                  ar ? 'تسجيل هذا المتصفح' : 'This browser registration',
                ),
                trailing: Text(switch (data?.thisDevice) {
                  true => ar ? 'مسجّل' : 'Registered',
                  false =>
                    ar ? 'غير مسجّل في البرنامج' : 'Not registered in program',
                  null => '—',
                }),
              ),
              ListTile(
                title: Text(
                  ar ? 'الأجهزة النشطة المسجلة' : 'Active registered devices',
                ),
                trailing: Text('${data?.registered ?? '—'}'),
              ),
              ListTile(
                title: Text(
                  ar
                      ? 'أجهزة أرسلت نبضًا خلال دقيقتين'
                      : 'Devices seen in the last 2 minutes',
                ),
                subtitle: Text(
                  ar
                      ? 'بحسب آخر نبض مسجل؛ ليس عدد الاتصالات المفتوحة.'
                      : 'Based on heartbeat, not live socket connections.',
                ),
                trailing: Text('${data?.recent ?? '—'}'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const SyncStatusCard(),
      ],
    );
  }
}
