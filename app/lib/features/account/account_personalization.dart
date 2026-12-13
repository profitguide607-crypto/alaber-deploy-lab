import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/authorization/permission_policy.dart';
import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';

/// تفضيلات «حسابي» محفوظة على هذا الجهاز (local-first): حجم الخط،
/// اعتماد العمليات المالية بالبصمة، وإظهار تقارير العميل حسب الصلاحية.
/// لا تلمس صلاحيات ولا سياسات — قراءة وتخزين تفضيل فقط.
class AccountPreferences {
  AccountPreferences(this._db);
  final LocalDatabase _db;
  static const _key = 'account_preferences';

  Map<String, dynamic> get all =>
      LocalEntityStore(_db).get('app_preferences', _key) ??
      {'font_scale': 1.0, 'biometric_payments': false, 'show_my_reports': true};

  void setFontScale(double v) => _put({...all, 'font_scale': v});
  void setBiometricPayments(bool v) => _put({...all, 'biometric_payments': v});
  void setShowMyReports(bool v) => _put({...all, 'show_my_reports': v});

  void _put(Map<String, dynamic> payload) {
    LocalEntityStore(_db).put(type: 'app_preferences', id: _key, payload: payload);
  }
}

final accountPreferencesProvider = FutureProvider<AccountPreferences>((ref) async {
  final db = await ref.watch(localDatabaseProvider.future);
  return AccountPreferences(db);
});

/// بطاقة «حسابي» المجمعة: الملف + كلمة المرور + المفضلة + التخصيص
/// (حجم الخط، البصمة للعمليات المالية، تقارير حسب الصلاحية) —
/// تقصّر القائمة الرئيسية وتظهر للعميل والزائر والطرف الإداري على السواء.
class AccountPersonalCard extends ConsumerWidget {
  const AccountPersonalCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).asData?.value;
    final prefsAsync = ref.watch(accountPreferencesProvider);
    return Card(
      child: ExpansionTile(
        leading: const Icon(Icons.person_outline),
        title: Text(
          Localizations.localeOf(context).languageCode == 'ar'
              ? 'حسابي'
              : 'My account',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(session?.displayName ?? session?.email ?? ''),
        children: [
          prefsAsync.maybeWhen(
            data: (prefs) => _PersonalizationBody(prefs: prefs),
            orElse: () => const Center(child: CircularProgressIndicator()),
          ),
          ListTile(
            leading: const Icon(Icons.favorite_border),
            title: Text(
              Localizations.localeOf(context).languageCode == 'ar'
                  ? 'مفضلتي'
                  : 'My favorites',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/favorites'),
          ),
          ListTile(
            leading: const Icon(Icons.password_rounded),
            title: Text(
              Localizations.localeOf(context).languageCode == 'ar'
                  ? 'تغيير كلمة المرور'
                  : 'Change password',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/change-password'),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

class _PersonalizationBody extends ConsumerStatefulWidget {
  const _PersonalizationBody({required this.prefs});
  final AccountPreferences prefs;

  @override
  ConsumerState<_PersonalizationBody> createState() =>
      _PersonalizationBodyState();
}

class _PersonalizationBodyState extends ConsumerState<_PersonalizationBody> {
  late double _fontScale;
  late bool _biometric;
  late bool _reports;

  @override
  void initState() {
    super.initState();
    _fontScale = ((widget.prefs.all['font_scale'] as num?) ?? 1.0).toDouble();
    _biometric = widget.prefs.all['biometric_payments'] == true;
    _reports = widget.prefs.all['show_my_reports'] == true;
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider).asData?.value;
    final canSeeReports = PermissionPolicy.screen(
      session,
      '/admin/reports',
      companyId: ref.watch(selectedCompanyProvider),
    );
    return Column(
      children: [
        ListTile(
          leading: const Icon(Icons.format_size),
          title: Text(
            Localizations.localeOf(context).languageCode == 'ar'
                ? 'حجم الخط: ${(_fontScale * 100).round()}%'
                : 'Font size: ${(_fontScale * 100).round()}%',
          ),
          subtitle: Slider(
            value: _fontScale,
            min: 0.85,
            max: 1.3,
            divisions: 9,
            label: '${(_fontScale * 100).round()}%',
            onChanged: (v) {
              setState(() => _fontScale = v);
              widget.prefs.setFontScale(v);
            },
          ),
        ),
        SwitchListTile(
          secondary: const Icon(Icons.fingerprint),
          title: Text(
            Localizations.localeOf(context).languageCode == 'ar'
                ? 'اعتماد العمليات المالية بالبصمة'
                : 'Approve financial operations with fingerprint',
          ),
          subtitle: Text(
            Localizations.localeOf(context).languageCode == 'ar'
                ? 'تُطلب البصمة قبل حفظ أي سند أو قيد مالي'
                : 'Fingerprint is required before saving any voucher or journal',
          ),
          value: _biometric,
          onChanged: (v) {
            setState(() => _biometric = v);
            widget.prefs.setBiometricPayments(v);
          },
        ),
        if (canSeeReports)
          SwitchListTile(
            secondary: const Icon(Icons.assessment_outlined),
            title: Text(
              Localizations.localeOf(context).languageCode == 'ar'
                  ? 'إظهار تقارير العميل'
                  : 'Show customer reports',
            ),
            subtitle: Text(
              Localizations.localeOf(context).languageCode == 'ar'
                  ? 'تقارير تخص حساب العميل حسب صلاحياته'
                  : 'Reports scoped to this account per permissions',
            ),
            value: _reports,
            onChanged: (v) {
              setState(() => _reports = v);
              widget.prefs.setShowMyReports(v);
            },
          ),
      ],
    );
  }
}
