import '../../core/authorization/permission_policy.dart';
import '../../core/widgets/header_tools.dart';

import 'package:flutter/material.dart';

import '../../core/database/local_database.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/routing/app_preferences.dart';
import '../../core/routing/unsaved_changes_guard.dart';
import '../../core/session/session_providers.dart';
import '../../core/widgets/save_feedback.dart';

import 'dart:convert';

import 'owner_handoff_panel.dart';
import 'workspace_scope_review_panel.dart';
import 'release_icon_panel.dart';
import 'app_share_link.dart';
import 'local_server_package_panel.dart';
import 'device_pairing_panel.dart';
import 'sync_dashboard_panel.dart';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:app/core/widgets/status_snack.dart';

part 'network_settings_editor_actions.dart';

class NetworkSettingsScreen extends ConsumerStatefulWidget {
  const NetworkSettingsScreen({super.key});
  @override
  ConsumerState<NetworkSettingsScreen> createState() => _NetworkSettingsState();
}

class _NetworkSettingsState extends ConsumerState<NetworkSettingsScreen> {
  NetworkSettings? _draft;
  NetworkSettings? _baseline;
  String? _autoDeviceId;
  final _feedback = SaveFeedbackController();
  final _guard = _NetworkSaveGuard();
  late Future<void> _ready;
  String? _error;
  int _revision = 0;
  int _section = 0;

  @override
  void initState() {
    super.initState();
    _ready = ref.read(networkSettingsProvider.notifier).waitUntilLoaded();
    _feedback.addListener(_changed);
  }

  @override
  void dispose() {
    _feedback.removeListener(_changed);
    _feedback.dispose();
    _guard.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _ready,
    builder: (context, result) {
      if (result.connectionState != ConnectionState.done) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      if (result.hasError) {
        return Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => setState(() {
                // Retry settings restoration only; never replace/reset the DB.
                ref.invalidate(networkSettingsProvider);
                _ready = ref
                    .read(networkSettingsProvider.notifier)
                    .waitUntilLoaded();
              }),
              child: const Text(
                'تعذر تحميل إعدادات الجهاز؛ لم يُطبّق تغيير. إعادة القراءة',
              ),
            ),
          ),
        );
      }
      return _body(context);
    },
  );

  Widget _body(BuildContext context) {
    final applied = ref.watch(networkSettingsProvider);
    if (_draft == null) {
      _baseline = _draft = applied;
      _feedback.load(_snapshot(applied), notify: false);
    }
    // R169: معرف الجهاز يُلتقط تلقائياً من هوية القاعدة المحلية؛ الإدخال
    // اليدوي يبقى ممكناً لكنه لم يعد شرطاً للربط.
    _autoDeviceId ??= ref.read(localDatabaseProvider).asData?.value.deviceId();
    final settings = _draft!;
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    return UnsavedChangesScope(
      controller: _guard,
      child: Scaffold(
        appBar: AppBar(
          actions: const [HeaderTools()],
          title: Text(
            arabic ? 'وضع التشغيل والمزامنة' : 'Operation and sync mode',
          ),
        ),
        body: Column(
          children: [
            SegmentedButton<int>(
              segments: [
                ButtonSegment(
                  value: 0,
                  label: Text(arabic ? "لوحة المزامنة" : "Overview"),
                ),
                ButtonSegment(
                  value: 1,
                  label: Text(
                    arabic ? "إعدادات الاتصال" : "Connection settings",
                  ),
                ),
              ],
              selected: {_section},
              onSelectionChanged: (value) =>
                  setState(() => _section = value.single),
            ),
            if (_section == 0) const Expanded(child: SyncDashboardPanel()),
            if (_section == 1)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    if (_error != null)
                      Semantics(liveRegion: true, child: Text(_error!)),
                    SaveFeedbackButton(
                      controller: _feedback,
                      onSave: _save,
                      label: 'حفظ إعدادات الجهاز',
                    ),
                  ],
                ),
              ),
            if (_section == 1)
              Expanded(
                child: AbsorbPointer(
                  absorbing: _feedback.busy,
                  child: ListView(
                    key: ValueKey(_revision),
                    padding: const EdgeInsets.all(20),
                    children: [
                      const LocalServerPackagePanel(),
                      const DevicePairingPanel(),
                      const WorkspaceScopeReviewPanel(),
                      const OwnerHandoffPanel(),
                      const AppShareLinkPanel(),
                      const ReleaseIconPanel(),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                arabic
                                    ? 'Offline-first مع Online اختياري'
                                    : 'Offline-first with optional Online',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                arabic
                                    ? 'تُحفظ الكتابات المحلية أولاً. المزامنة التلقائية متوقفة افتراضياً؛ عند تفعيلها تُرسل العمليات المعلقة للخادم عندما تسمح إعدادات الشبكة.'
                                    : 'Local writes are preserved first. Automatic background sync is off by default; pending operations are sent only after you enable it and allow network access.',
                              ),
                              const SizedBox(height: 16),
                              RadioGroup<NetworkMode>(
                                groupValue: settings.mode,
                                onChanged: (value) {
                                  if (value != null) {
                                    _edit(settings.copyWith(mode: value));
                                  }
                                },
                                child: Column(
                                  children: [
                                    RadioListTile<NetworkMode>(
                                      value: NetworkMode.hybrid,
                                      title: Text(
                                        arabic
                                            ? 'هجين: محلي أولاً + اتصال اختياري'
                                            : 'Hybrid: local-first + optional network',
                                      ),
                                      subtitle: Text(
                                        arabic
                                            ? 'لا يعني تشغيل المزامنة تلقائياً'
                                            : 'Does not enable background sync by itself',
                                      ),
                                    ),
                                    RadioListTile<NetworkMode>(
                                      value: NetworkMode.offline,
                                      title: Text(
                                        arabic ? 'Offline فقط' : 'Offline only',
                                      ),
                                      subtitle: Text(
                                        arabic
                                            ? 'يمنع كل طلبات الشبكة'
                                            : 'Blocks all network requests',
                                      ),
                                    ),
                                    RadioListTile<NetworkMode>(
                                      value: NetworkMode.onlineOnly,
                                      title: Text(
                                        arabic ? 'Online-only' : 'Online-only',
                                      ),
                                      subtitle: Text(
                                        arabic
                                            ? 'المزامنة تلقائية على الويب؛ يبقى التخزين المحلي'
                                            : 'Automatic sync on web; local storage remains enabled',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              SwitchListTile.adaptive(
                                contentPadding: EdgeInsets.zero,
                                value: settings.automaticSyncEnabled,
                                title: Text(
                                  arabic
                                      ? 'السماح بالمزامنة التلقائية'
                                      : 'Enable automatic sync',
                                ),
                                subtitle: Text(
                                  arabic
                                      ? 'عند الإيقاف تبقى التغييرات المعلقة على هذا الجهاز ولا تُرسل للخادم.'
                                      : 'When off, pending changes stay on this device and are not sent to the server.',
                                ),
                                onChanged:
                                    (kIsWeb &&
                                            settings.mode ==
                                                NetworkMode.onlineOnly) ||
                                        !settings.allowsNetwork
                                    ? null
                                    : (enabled) => _edit(
                                        settings.copyWith(syncEnabled: enabled),
                                      ),
                              ),
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: const Icon(Icons.swap_horiz),
                                title: Text(
                                  arabic
                                      ? 'استخدام أي شبكة متاحة'
                                      : 'Use any available network',
                                ),
                                subtitle: Text(
                                  arabic
                                      ? 'يختار نظام التشغيل Wi‑Fi أو بيانات الهاتف (3G/4G/5G)، دون تقييد نوع الشبكة.'
                                      : 'The operating system selects Wi-Fi or mobile data (3G/4G/5G); no network type is restricted.',
                                ),
                              ),
                              DropdownButtonFormField<DeviceRole>(
                                isExpanded: true,
                                initialValue: settings.deviceRole,
                                decoration: InputDecoration(
                                  labelText: arabic
                                      ? 'دور الجهاز'
                                      : 'Device role',
                                ),
                                items: [
                                  DropdownMenuItem(
                                    value: DeviceRole.mainServer,
                                    child: Text(
                                      arabic
                                          ? 'الجهاز الرئيسي / المدير'
                                          : 'Main server / manager',
                                    ),
                                  ),
                                  DropdownMenuItem(
                                    value: DeviceRole.terminal,
                                    child: Text(
                                      arabic ? 'جهاز طرفي' : 'Terminal',
                                    ),
                                  ),
                                  DropdownMenuItem(
                                    value: DeviceRole.customerWeb,
                                    child: Text(
                                      arabic ? 'واجهة العملاء' : 'Customer web',
                                    ),
                                  ),
                                  DropdownMenuItem(
                                    value: DeviceRole.employeeWeb,
                                    child: Text(
                                      arabic
                                          ? 'واجهة الموظفين'
                                          : 'Employee web',
                                    ),
                                  ),
                                ],
                                onChanged: (value) {
                                  if (value != null) {
                                    _edit(settings.copyWith(deviceRole: value));
                                  }
                                },
                              ),
                              SwitchListTile.adaptive(
                                contentPadding: EdgeInsets.zero,
                                value: settings.managedByMainServer,
                                title: Text(
                                  arabic
                                      ? 'إدارة هذا الجهاز عبر الجهاز الرئيسي'
                                      : 'Managed by the main server',
                                ),
                                subtitle: Text(
                                  arabic
                                      ? 'عند التفعيل للأجهزة غير الرئيسية يُستخدم عنوان الجهاز الرئيسي المحلي ولا يُكشف عنوان السحابة.'
                                      : 'For non-main devices, use the local main-server endpoint and never expose the cloud URL.',
                                ),
                                onChanged: (managed) => _edit(
                                  settings.copyWith(
                                    managedByMainServer: managed,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              DropdownButtonFormField<SyncLink>(
                                isExpanded: true,
                                initialValue: settings.preferredLink,
                                decoration: InputDecoration(
                                  labelText: arabic
                                      ? 'قناة الربط المفضلة'
                                      : 'Preferred link',
                                ),
                                items: [
                                  DropdownMenuItem(
                                    value: SyncLink.automatic,
                                    child: Text(
                                      arabic ? 'تلقائي: أي اتصال متاح' : 'Automatic: any available connection',
                                    ),
                                  ),
                                  DropdownMenuItem(
                                    value: SyncLink.localServer,
                                    child: Text(
                                      arabic
                                          ? 'الجهاز الرئيسي المحلي'
                                          : 'Local main server',
                                    ),
                                  ),
                                ],
                                onChanged: (value) {
                                  if (value != null) {
                                    _edit(
                                      settings.copyWith(preferredLink: value),
                                    );
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Card(
                        child: ListTile(
                          leading: Icon(
                            applied.usesLocalCoordinator
                                ? Icons.router_outlined
                                : Icons.cloud_outlined,
                          ),
                          title: Text(
                            arabic
                                ? 'عنوان API المستخدم فعلياً'
                                : 'API endpoint currently in use',
                          ),
                          subtitle: Text(
                            arabic
                                ? '${applied.effectiveApiBaseUrl}\nالمصدر: ${_sourceLabel(applied.effectiveApiBaseUrlSource, arabic)}'
                                : '${applied.effectiveApiBaseUrl}\nSource: ${_sourceLabel(applied.effectiveApiBaseUrlSource, arabic)}',
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        initialValue: settings.apiBaseUrl,
                        decoration: InputDecoration(
                          labelText: arabic ? 'عنوان API' : 'API base URL',
                          helperText: arabic
                              ? 'عنوان احتياطي صالح؛ راجع العنوان المستخدم فعلياً أعلاه.'
                              : 'Validated fallback URL; see the active endpoint above.',
                          border: const OutlineInputBorder(),
                        ),
                        keyboardType: TextInputType.url,
                        onChanged: (value) =>
                            _edit(settings.copyWith(apiBaseUrl: value)),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        initialValue: settings.localCoordinatorUrl,
                        decoration: InputDecoration(
                          labelText: arabic
                              ? 'عنوان الجهاز الرئيسي داخل الشبكة'
                              : 'Local main server URL',
                          helperText: arabic
                              ? 'يستخدمه الجهاز الطرفي أو الجهاز المُدار محلياً؛ لا يتصل بالسحابة مباشرة.'
                              : 'Used by terminals and locally managed devices; they do not connect to cloud directly.',
                          border: const OutlineInputBorder(),
                        ),
                        keyboardType: TextInputType.url,
                        onChanged: (value) => _edit(
                          settings.copyWith(localCoordinatorUrl: value),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        initialValue: settings.cloudApiBaseUrl,
                        enabled: settings.isMainServer,
                        decoration: InputDecoration(
                          labelText: arabic
                              ? 'عنوان API السحابي'
                              : 'Cloud API URL',
                          helperText: arabic
                              ? 'يعبئه المدير على الجهاز الرئيسي، وهو مسار الجهاز الرئيسي وواجهات الويب.'
                              : 'Configured by the manager; used by the main server and web roles.',
                          border: const OutlineInputBorder(),
                        ),
                        keyboardType: TextInputType.url,
                        onChanged: (value) =>
                            _edit(settings.copyWith(cloudApiBaseUrl: value)),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        initialValue: settings.programId,
                        decoration: InputDecoration(
                          labelText: arabic ? 'معرف البرنامج' : 'Program ID',
                          border: const OutlineInputBorder(),
                        ),
                        onChanged: (value) =>
                            _edit(settings.copyWith(programId: value)),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        initialValue: settings.deviceId.isEmpty
                            ? (_autoDeviceId ?? '')
                            : settings.deviceId,
                        decoration: InputDecoration(
                          labelText: arabic
                              ? 'معرف الجهاز الطرفي (يُلتقط تلقائياً)'
                              : 'Terminal device ID (auto-captured)',
                          border: const OutlineInputBorder(),
                        ),
                        onChanged: (value) => _edit(
                          settings.copyWith(
                            deviceId: value.isEmpty
                                ? (_autoDeviceId ?? '')
                                : value,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      ListTile(
                        leading: Icon(
                          !applied.automaticSyncEnabled ||
                                  !applied.allowsNetwork
                              ? Icons.cloud_off_outlined
                              : Icons.cloud_done_outlined,
                        ),
                        title: Text(
                          arabic
                              ? !applied.automaticSyncEnabled
                                    ? 'المزامنة التلقائية متوقفة'
                                    : applied.allowsNetwork
                                    ? 'المزامنة التلقائية مفعلة'
                                    : 'المزامنة مفعلة لكن الشبكة محظورة'
                              : !applied.automaticSyncEnabled
                              ? 'Automatic sync is off'
                              : applied.allowsNetwork
                              ? 'Automatic sync is enabled'
                              : 'Sync enabled but network access is blocked',
                        ),
                        subtitle: Text(
                          arabic ? 'كل تغيير محلي يبقى محفوظاً في SQLite' : 'Every local change remains persisted in SQLite',
                        ),
                      ),
                      // R177: بطاقة الحالة الحية — الوضع الفعلي، آخر مزامنة،
                      // المعلّق والتعارضات غير المحلولة (تتحدث تلقائياً).
                      const SizedBox(height: 12),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
