import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/networking/device_pairing.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import 'local_user_admin_repository.dart';

/// Reuses the existing network settings page; no account creation or role grant.
class DevicePairingPanel extends ConsumerStatefulWidget {
  const DevicePairingPanel({super.key});
  @override
  ConsumerState<DevicePairingPanel> createState() => _DevicePairingPanelState();
}

class _DevicePairingPanelState extends ConsumerState<DevicePairingPanel> {
  final _code = TextEditingController();
  final _target = TextEditingController();
  bool _busy = false;
  String? _ticket;
  bool? _succeeded;
  String _role = 'terminal';
  // R178: قائمة الحسابات المسجلة للشركة — اختيار المستهدف من فلتر جاهز
  // بدل إدخال المعرف يدوياً؛ الإدخال اليدوي يبقى بديلاً عند غياب القائمة.
  List<Map<String, dynamic>> _users = const [];
  String? _targetUserId;

  @override
  void initState() {
    super.initState();
    _loadUsers();
  }

  Future<void> _loadUsers() async {
    final company = ref.read(selectedCompanyProvider);
    if (company == null) return;
    try {
      final users = await ref
          .read(localUserAdminRepositoryProvider)
          .listForCompany(company);
      if (mounted) setState(() => _users = users);
    } catch (_) {
      // لا قائمة؟ يبقى الإدخال اليدوي متاحاً كما هو بلا أي كسر.
    }
  }

  void _clear() {
    _code.clear();
    _target.clear();
    _ticket = null;
    _succeeded = null;
  }

  @override
  void dispose() {
    _code.dispose();
    _target.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() work) async {
    if (_busy) return;
    final actor = ref.read(sessionProvider).asData?.value;
    final company = ref.read(selectedCompanyProvider);
    final authority = ref.read(networkSettingsProvider).effectiveApiBaseUrl;
    bool current() =>
        mounted &&
        identical(ref.read(sessionProvider).asData?.value, actor) &&
        ref.read(selectedCompanyProvider) == company &&
        ref.read(networkSettingsProvider).effectiveApiBaseUrl == authority;
    setState(() {
      _busy = true;
      _succeeded = null;
    });
    try {
      await work();
      if (current()) {
        setState(() => _succeeded = true);
      }
    } catch (_) {
      if (current()) {
        setState(() => _succeeded = false);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    String t(String arabic, String english) => ar ? arabic : english;
    ref.listen(sessionProvider, (_, _) => _clear());
    ref.listen(selectedCompanyProvider, (_, _) => _clear());
    ref.listen(networkSettingsProvider, (_, _) => _clear());
    final actor = ref.watch(sessionProvider).asData?.value;
    final company = ref.watch(selectedCompanyProvider);
    if (actor == null ||
        !actor.isActive ||
        actor.isGuest ||
        actor.mustChangePassword ||
        company == null) {
      return const SizedBox.shrink();
    }
    if (actor.isLocalOnly) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            t(
              'الاقتران الآمن يحتاج ربط الهوية المحلية بحساب موثق على سلطة السيرفر. دور المالك المحلي وحده لا يمنح صلاحية على خادم آخر. بياناتك المحلية تبقى محفوظة.',
              'To pair a device, link your local identity to a verified server account. Your local data stays on this device.',
            ),
          ),
        ),
      );
    }
    final paired = ref.watch(pairedDeviceProvider).asData?.value;
    final settings = ref.watch(networkSettingsProvider);
    final manage =
        actor.hasPermissionFor(company, 'companies:manage') &&
        actor.hasPermissionFor(company, 'users:manage');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              t(
                'اقتران جهاز بالحساب والشركة',
                'Pair a device with this account and company',
              ),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              paired == null
                  ? t(
                      'لا يوجد اقتران محفوظ لهذا الحساب والشركة والعنوان.',
                      'No pairing is saved for this account, company, and server address.',
                    )
                  : t(
                      'اقتران محفوظ لهذا الحساب والشركة؛ ليس إثبات مزامنة مكتملة.',
                      'Pairing is saved for this account and company. Sync has not been verified.',
                    ),
            ),
            Text(
              t(
                'يلزم اتصال HTTPS موثوق للأجهزة الأخرى. يُستخدم رمز الدعوة مرة واحدة خلال خمس دقائق، وتبقى صلاحيات الحساب الحالية كما هي.',
                'Other devices need a trusted HTTPS connection. The invitation expires after five minutes and can be used once. Existing account permissions still apply.',
              ),
            ),
            TextField(
              controller: _code,
              obscureText: true,
              enableSuggestions: false,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: t('رمز دعوة الاقتران', 'Pairing invitation code'),
              ),
              maxLength: 43,
              enabled: !_busy,
            ),
            FilledButton(
              onPressed: _busy || !settings.allowsNetwork
                  ? null
                  : () => _run(() async {
                      await ref
                          .read(devicePairingClientProvider)
                          .claim(_code.text);
                      _code.clear();
                    }),
              child: Text(t('اعتماد اقتران هذا الجهاز', 'Pair this device')),
            ),
            if (manage) ...[
              const Divider(),
              if (_users.isNotEmpty)
                DropdownButtonFormField<String>(
                  initialValue: _targetUserId,
                  decoration: InputDecoration(
                    labelText: t(
                      'الحساب المستهدف (اختر من المسجلين)',
                      'Target account (pick a registered user)',
                    ),
                    helperText: t(
                      'المعرّف يُملأ تلقائياً من الحساب المختار.',
                      'The ID is filled from the selected account.',
                    ),
                  ),
                  items: [
                    for (final user in _users)
                      DropdownMenuItem(
                        value: '${user['id']}',
                        child: Text(
                          '${user['display_name'] ?? user['name_ar'] ?? user['name'] ?? user['id']} — ${user['id']}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _targetUserId = value),
                )
              else
                TextField(
                  controller: _target,
                  decoration: InputDecoration(
                    labelText: t(
                      'معرف الحساب المسجل المستهدف',
                      'Registered account ID',
                    ),
                  ),
                  enabled: !_busy,
                  maxLength: 160,
                ),
              DropdownButtonFormField<String>(
                initialValue: _role,
                items: [
                  DropdownMenuItem(
                    value: 'terminal',
                    child: Text(t('طرفية', 'Terminal')),
                  ),
                  DropdownMenuItem(
                    value: 'customer_web',
                    child: Text(t('متجر العميل', 'Customer storefront')),
                  ),
                  DropdownMenuItem(
                    value: 'employee_web',
                    child: Text(t('واجهة موظف', 'Staff interface')),
                  ),
                ],
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _role = value ?? 'terminal'),
              ),
              OutlinedButton(
                onPressed: _busy || !settings.allowsNetwork
                    ? null
                    : () => _run(() async {
                        final result = await ref
                            .read(dioProvider)
                            .post<Map<String, dynamic>>(
                              '/devices/pairing/invitations',
                              data: {
                                'programId': settings.programId,
                                'companyId': company,
                                'targetUserId':
                                    (_targetUserId ?? _target.text).trim(),
                                'role': _role,
                              },
                            );
                        if (mounted &&
                            identical(
                              ref.read(sessionProvider).asData?.value,
                              actor,
                            ) &&
                            ref.read(selectedCompanyProvider) == company &&
                            ref
                                    .read(networkSettingsProvider)
                                    .effectiveApiBaseUrl ==
                                settings.effectiveApiBaseUrl) {
                          setState(
                            () => _ticket = result.data?['token']?.toString(),
                          );
                        }
                      }),
                child: Text(
                  t(
                    'إصدار دعوة للحساب المحدد',
                    'Create invitation for this account',
                  ),
                ),
              ),
              if (_ticket != null)
                SelectableText(
                  t(
                    'رمز مؤقت — شاركه فقط مع الحساب المحدد:\n$_ticket',
                    'Temporary code — share only with this account:\n$_ticket',
                  ),
                ),
            ],
            if (_succeeded != null)
              Text(
                _succeeded!
                    ? t(
                        'تمت العملية. لم تُتحقق المزامنة بعد.',
                        'Action completed. Sync has not been verified.',
                      )
                    : t(
                        'تعذر تأكيد العملية. إذا انقطع الرد، اطلب من المسؤول مراجعة الجهاز قبل إنشاء دعوة جديدة.',
                        'Could not confirm the action. If the connection dropped, ask an administrator to check the device before creating another invitation.',
                      ),
              ),
          ],
        ),
      ),
    );
  }
}
