import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../auth/auth_repository.dart';

/// Guidance inside existing settings, not another administration screen.
/// No credentials, auto-enablement, acceptance override or write capability.
class OwnerHandoffPanel extends ConsumerWidget {
  const OwnerHandoffPanel({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.watch(localDatabaseProvider).asData?.value;
    var actor = ref.watch(sessionProvider).asData?.value;
    if (db == null || actor == null) return const SizedBox.shrink();
    if (actor.isLocalOnly && !actor.isGuest) {
      final saved = LocalEntityStore(db).get('session_user', actor.id);
      if (saved == null) return const SizedBox.shrink();
      actor = SessionUser.fromJson(saved);
    }
    if (!actor.isActive ||
        !actor.isWorkspaceOwner ||
        actor.mustChangePassword) {
      return const SizedBox.shrink();
    }
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    String t(String a, String e) => ar ? a : e;
    final settings = ref.watch(networkSettingsProvider);
    final company = ref.watch(selectedCompanyProvider);
    final links = <({String ar, String en, String path, String permission})>[
      (
        ar: 'الشركة والهوية وأرقام المالك',
        en: 'Company identity and owner contacts',
        path: '/admin/company-profile',
        permission: 'companies:manage',
      ),
      (
        ar: 'الشركات والمستخدمون والصلاحيات',
        en: 'Companies, users and permissions',
        path: '/admin/companies',
        permission: 'companies:manage',
      ),
      (
        ar: 'العملات ودليل الحسابات',
        en: 'Currencies and chart of accounts',
        path: '/admin/currencies',
        permission: 'companies:manage',
      ),
      (
        ar: 'المحافظ والبنوك ووسائل التحويل',
        en: 'Wallets, banks and transfer methods',
        path: '/admin/banks',
        permission: 'companies:manage',
      ),
      (
        ar: 'ضريبة المبيعات ونسبتها وحسابها',
        en: 'Sales tax, rates and ledger account',
        path: '/admin/tax-policy',
        permission: 'companies:manage',
      ),
      (
        ar: 'فئات التوصيل وأسعارها المعتمدة',
        en: 'Approved delivery categories and fees',
        path: '/admin/delivery-categories',
        permission: 'shipping:manage',
      ),
      (
        ar: 'المساعد وواتساب وإعداد الربط',
        en: 'Assistant, WhatsApp and connection setup',
        path: '/admin/connect',
        permission: 'companies:manage',
      ),
      (
        ar: 'البيانات والنسخ الاحتياطي ومراجعة العمليات',
        en: 'Data, backups and operation review',
        path: '/admin/local-data',
        permission: 'companies:manage',
      ),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              t(
                'تسليم النسخة العامة — إعدادات المالك المؤجلة',
                'Generic handoff — deferred owner configuration',
              ),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              t(
                'لا توجد أسماء شركات أو مزود دفع مفروضة هنا. راجع الإعدادات الفعلية قبل التفعيل. هذه القائمة إرشاد وليست شهادة جاهزية إنتاج.',
                'No company identity or payment provider is imposed here. Review actual settings before activation. This checklist is guidance, not production certification.',
              ),
            ),
            const SizedBox(height: 8),
            Text(
              t(
                'الشبكة: ${settings.allowsNetwork ? 'مسموحة' : 'محظورة'} · المزامنة التلقائية: ${settings.automaticSyncEnabled ? 'مفعلة' : 'متوقفة'}',
                'Network: ${settings.allowsNetwork ? 'allowed' : 'blocked'} · Automatic sync: ${settings.automaticSyncEnabled ? 'enabled' : 'off'}',
              ),
            ),
            if (db.requiresRestoreReview)
              Text(
                t(
                  'مراجعة الاستعادة مطلوبة؛ لا تزيلها هذه القائمة ولا تتيح الاتصال المحظور.',
                  'Restore review is required; this checklist cannot clear it or bypass the network hold.',
                ),
              ),
            for (final link in links)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.settings_outlined),
                title: Text(ar ? link.ar : link.en),
                trailing: const Icon(Icons.chevron_right),
                onTap:
                    company != null &&
                        actor.hasPermissionFor(company, link.permission)
                    ? () => context.push(link.path)
                    : null,
              ),
            const Divider(),
            Text(
              t(
                'المزود الخارجي: يختاره المالك ويعتمد عقده وبيئة اختباره. أسرار API وwebhook تُضبط على السيرفر فقط، ولا تُدخل في المتصفح. لا يوجد تحويل أو استرداد حقيقي بمجرد فتح تطبيق دفع.',
                'The owner selects and approves the external provider and its test environment. API and webhook secrets belong on the server, never in the browser. Opening a payment app does not execute or prove a transfer or refund.',
              ),
            ),
            Text(
              t(
                'العمليات التاريخية ومحاولات الدفع المعلّقة: تبقى بأدلتها للمصالحة. لا تعتبر القائمة غياب البيانات أو رجوع التطبيق إثباتاً للتنفيذ أو عدمه، ولا تحرر أي حجز.',
                'Historical operations and pending payment attempts retain their evidence for reconciliation. This checklist treats neither missing data nor an app return as proof and releases no hold.',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
