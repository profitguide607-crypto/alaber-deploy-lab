import '../../core/widgets/header_tools.dart';
import 'guest_authority_card.dart';
import '../customers/account_membership_card.dart';
import '../account/device_identity_card.dart';
import '../account/account_personalization.dart';
import '../../core/authorization/permission_policy.dart';

import 'package:flutter/material.dart';

import '../../core/widgets/company_scope_picker.dart';
import '../../core/widgets/account_sign_out_button.dart';
import '../../core/routing/app_preferences.dart';
import '../catalog/catalog_repository.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/localization/app_strings.dart';
import '../../core/session/session_providers.dart';
import '../../core/theme/theme_preferences.dart';
import 'account_admin_menu.dart';
import 'account_application_menu.dart';
import 'account_address_editor.dart';
import '../../core/database/local_database.dart';
import '../cart/commerce_repository.dart';
import 'package:app/core/widgets/status_snack.dart';

class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).asData?.value;
    final addresses = ref.watch(addressesProvider);
    final company = ref.watch(selectedCompanyProvider);
    final needsAddressCompany =
        session?.isLocalOnly == true &&
        session?.isGuest == false &&
        (company == null || company.isEmpty);
    String text(String ar, String en) => context.strings.isArabic ? ar : en;
    return Scaffold(
      appBar: AppBar(
        title: Text(context.strings.account),
        actions: const [HeaderTools()],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (session == null || session.isGuest)
            Card(
              child: ListTile(
                key: const Key('account-register'),
                leading: const Icon(Icons.person_add_alt_1),
                title: Text(
                  context.strings.isArabic ? 'إنشاء حساب' : 'Create account',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/register'),
              ),
            ),
          const AccountPersonalCard(),
          const AccountMembershipCard(),
          const GuestAuthorityCard(),
          const DeviceIdentityCard(),
          if (PermissionPolicy.screen(
            session,
            '/messages',
            companyId: ref.watch(selectedCompanyProvider),
          ))
            Card(
              child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.support_agent)),
                title: const Text('المساعد الذكي والتواصل'),
                subtitle: const Text(
                  'المساعد الذكي، رسائل العملاء والدردشة، موصلات وتواصل',
                ),
                onTap: () => context.push('/communication'),
              ),
            ),
          Card(
              child: ListTile(
                leading: const Icon(Icons.forum_outlined),
                title: Text(
                  text(
                    'الرسائل وخدمة العملاء',
                    'Messages and customer support',
                  ),
                ),
                subtitle: Text(
                  text(
                    'محادثات فردية ومجموعات داخل التطبيق',
                    'Direct and group conversations in the app',
                  ),
                ),
                onTap: () => context.push('/messages'),
              ),
            ),
          Card(
            child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.person_outline)),
              title: Text(session?.displayName ?? session?.email ?? ''),
              subtitle: Text(session?.email ?? ''),
            ),
          ),
          if (session != null &&
              !session.isGuest &&
              !session.isLocalOnly &&
              session.loginIdentifier != null)
            Card(
              child: ListTile(
                title: Text(
                  text('معرّف الدخول الخاص بحسابك', 'Your sign-in identifier'),
                ),
                subtitle: SelectableText(session.loginIdentifier!),
              ),
            ),
          if (session != null &&
              !session.isGuest &&
              !session.isLocalOnly &&
              session.companyRoles.isNotEmpty)
            ref
                .watch(companiesProvider)
                .when(
                  loading: () => const LinearProgressIndicator(),
                  error: (_, _) => TextButton(
                    onPressed: () => ref.invalidate(companiesProvider),
                    child: Text(
                      text(
                        'إعادة تحميل الشركات المسموح بها',
                        'Reload available companies',
                      ),
                    ),
                  ),
                  data: (companies) => CompanyScopePicker(
                    companies: companies
                        .where((c) => session.companyRoles.containsKey(c.id))
                        .toList(),
                    selected: ref.watch(selectedCompanyProvider),
                    onChanged: (id) {
                      if (id == null || !session.companyRoles.containsKey(id)) {
                        return;
                      }
                      ref.read(selectedWarehouseProvider.notifier).select(null);
                      ref.read(selectedCompanyProvider.notifier).select(id);
                    },
                  ),
                ),
          if (session != null)
            Card(
              child: ListTile(
                leading: const Icon(Icons.notifications_outlined),
                title: Text(
                  Localizations.localeOf(context).languageCode == 'ar'
                      ? 'صندوق الإشعارات'
                      : 'Notifications',
                ),
                subtitle: Text(
                  Localizations.localeOf(context).languageCode == 'ar'
                      ? 'عرض التنبيهات وتحديث حالتها'
                      : 'View and manage your notifications',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/notifications'),
              ),
            ),
          if (session != null && !session.isGuest && !session.isLocalOnly)
            Card(
              child: ListTile(
                leading: const Icon(Icons.devices_outlined),
                title: Text(context.strings.sessionManagement),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/account/sessions'),
              ),
            ),
          Card(
            child: SwitchListTile(
              secondary: const Icon(Icons.dark_mode_outlined),
              title: Text(
                Localizations.localeOf(context).languageCode == 'ar'
                    ? 'المظهر الداكن'
                    : 'Dark appearance',
              ),
              subtitle: Text(
                Localizations.localeOf(context).languageCode == 'ar'
                    ? 'حفظ الاختيار على هذا الجهاز'
                    : 'Save preference on this device',
              ),
              value: ref.watch(themeModeProvider) == ThemeMode.dark,
              onChanged: (enabled) => ref
                  .read(themeModeProvider.notifier)
                  .setMode(enabled ? ThemeMode.dark : ThemeMode.light),
            ),
          ),
          if (PermissionPolicy.screen(session, '/account/network-settings'))
            Card(
              child: ListTile(
                leading: const Icon(Icons.sync_alt_outlined),
                title: Text(
                  text('وضع التشغيل والمزامنة', 'Operating mode and sync'),
                ),
                subtitle: Text(
                  text(
                    'خيارات الاتصال والمزامنة',
                    'Connection and synchronization options',
                  ),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/account/network-settings'),
              ),
            ),
          ...accountAdminMenu(context, ref),
          Card(
            child: ExpansionTile(
              leading: const Icon(Icons.local_shipping_outlined),
              title: Text(
                context.strings.isArabic
                    ? 'عناوين التسليم'
                    : 'Delivery addresses',
              ),
              children: [
                const SizedBox(height: 18),
                Text(
                  context.strings.isArabic
                      ? 'عناوين التسليم المحفوظة تُستخدم عند إتمام الطلب. التغطية والرسوم تحددهما إدارة الشحن.'
                      : 'Saved delivery addresses are used at checkout. Coverage and fees are set by shipping management.',
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.strings.deliveryAddress,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      tooltip: context.strings.addAddress,
                      onPressed:
                          session == null ||
                              session.isGuest ||
                              !session.isActive ||
                              session.mustChangePassword ||
                              needsAddressCompany
                          ? null
                          : () => _showAddressForm(context, ref),
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
                if (needsAddressCompany)
                  Text(
                    text(
                      'اختر شركة متاحة لحسابك من المتجر قبل إضافة عنوان.',
                      'Select an available company in the store before adding an address.',
                    ),
                  ),
                addresses.when(
                  loading: () => const Center(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: CircularProgressIndicator(),
                    ),
                  ),
                  error: (error, _) => TextButton(
                    onPressed: () => ref.invalidate(addressesProvider),
                    child: Text(context.strings.retry),
                  ),
                  data: (items) => items.isEmpty
                      ? Text(context.strings.empty)
                      : Column(
                          children: [
                            for (final address in items)
                              Card(
                                child: ListTile(
                                  leading: const Icon(
                                    Icons.location_on_outlined,
                                  ),
                                  title: Text(
                                    '${address.recipient} · ${address.city}',
                                  ),
                                  subtitle: Text(
                                    '${address.phone}\n${address.addressLine} · ${address.countryCode}',
                                  ),
                                  isThreeLine: true,
                                  trailing: PopupMenuButton<String>(
                                    onSelected: (action) async {
                                      if (action == 'edit') {
                                        await _showAddressForm(
                                          context,
                                          ref,
                                          existing: address,
                                        );
                                      }
                                      if (!context.mounted) return;
                                      if (action == 'delete') {
                                        await _deleteAddress(
                                          context,
                                          ref,
                                          address.id,
                                        );
                                      }
                                    },
                                    itemBuilder: (_) => const [
                                      PopupMenuItem(
                                        value: 'edit',
                                        child: Text('تعديل'),
                                      ),
                                      PopupMenuItem(
                                        value: 'delete',
                                        child: Text('حذف'),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                ),
              ],
            ),
          ),
          if (session?.hasPermissionInAnyCompany('accounting:read') == true)
            Card(
              child: ListTile(
                key: const ValueKey('main-customers-hub'),
                leading: const Icon(Icons.groups_outlined),
                title: Text(text('العملاء والزوار', 'Customers & visitors')),
                trailing: const Icon(Icons.chevron_left),
                onTap: () => context.push('/admin/customers'),
              ),
            ),
          if (session?.hasPermissionInAnyCompany('accounting:read') == true)
            Card(
              child: ListTile(
                key: const ValueKey('main-accounts-hub'),
                leading: const Icon(Icons.account_balance_wallet_outlined),
                title: Text(text('الحسابات', 'Accounts')),
                subtitle: Text(
                  text(
                    'سندات القبض والصرف والقيود وفواتير البيع الإدارية',
                    'Receipts, payments, journals and admin invoices',
                  ),
                ),
                trailing: const Icon(Icons.chevron_left),
                onTap: () => context.push('/admin/accounts-hub'),
              ),
            ),
          if (session?.hasPermissionInAnyCompany('reports:read') == true)
            Card(
              child: ListTile(
                key: const ValueKey('main-reports-hub'),
                leading: const Icon(Icons.assessment_outlined),
                title: Text(text('التقارير', 'Reports')),
                trailing: const Icon(Icons.chevron_left),
                onTap: () => context.push('/admin/reports'),
              ),
            ),
          const AccountApplicationMenu(),
          const SizedBox(height: 18),
          const AccountSignOutButton(),
        ],
      ),
    );
  }

  Future<void> _showAddressForm(
    BuildContext context,
    WidgetRef ref, {
    CustomerAddress? existing,
  }) async {
    final actor = ref.read(sessionProvider).asData?.value;
    final company = ref.read(selectedCompanyProvider);
    final database = ref.read(localDatabaseProvider).asData?.value;
    bool current() =>
        context.mounted &&
        actor != null &&
        database != null &&
        identical(actor, ref.read(sessionProvider).asData?.value) &&
        identical(database, ref.read(localDatabaseProvider).asData?.value) &&
        company == ref.read(selectedCompanyProvider);
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AccountAddressEditor(
        existing: existing,
        isCurrent: current,
        onSave: (input) async {
          if (!current()) throw StateError('address_editor_context_changed');
          final repo = ref.read(commerceRepositoryProvider);
          if (existing == null) {
            return repo.addAddress(
              recipient: input['recipient']!,
              phone: input['phone']!,
              countryCode: input['countryCode']!,
              city: input['city']!,
              addressLine: input['addressLine']!,
            );
          }
          return repo.updateAddress(
            id: existing.id,
            recipient: input['recipient']!,
            phone: input['phone']!,
            countryCode: input['countryCode']!,
            city: input['city']!,
            addressLine: input['addressLine']!,
          );
        },
      ),
    );
    if (saved == true && current()) ref.invalidate(addressesProvider);
  }

  Future<void> _deleteAddress(
    BuildContext context,
    WidgetRef ref,
    String id,
  ) async {
    final actor = ref.read(sessionProvider).asData?.value;
    final database = ref.read(localDatabaseProvider).asData?.value;
    final company = ref.read(selectedCompanyProvider);
    bool current() =>
        context.mounted &&
        actor != null &&
        database != null &&
        actor.isActive &&
        !actor.isGuest &&
        !actor.mustChangePassword &&
        identical(actor, ref.read(sessionProvider).asData?.value) &&
        identical(database, ref.read(localDatabaseProvider).asData?.value) &&
        company == ref.read(selectedCompanyProvider);
    if (!current()) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('حذف العنوان'),
        content: const Text('هل تريد حذف هذا العنوان؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(context.strings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed != true || !current()) return;
    try {
      await ref.read(commerceRepositoryProvider).deleteAddress(id);
      ref.invalidate(addressesProvider);
    } catch (_) {
      if (context.mounted) {
        showAutoSnack(context, context.strings.networkError);
      }
    }
  }
}
