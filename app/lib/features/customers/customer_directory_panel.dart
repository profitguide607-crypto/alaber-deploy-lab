import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/authorization/permission_policy.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import 'customer_membership_repository.dart';
import 'customer_registration.dart';
import 'customer_profile_sheet.dart';
import 'package:app/core/widgets/status_snack.dart';

Future<void> editCustomerMembership(
  BuildContext context,
  WidgetRef ref,
  Map<String, dynamic> customer,
) async {
  final captured = ref.read(sessionProvider).asData?.value;
  final company = ref.read(selectedCompanyProvider);
  final membership = customer['membership'] as Map?;
  var kind =
      CustomerKind.values
          .where((v) => v.name == (membership?['kind'] ?? customer['kind']))
          .firstOrNull ??
      CustomerKind.cash;
  var active = membership?['active'] != false,
      archived = membership?['archived'] == true;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: const Text('عضوية العميل'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'هل ترغب في إضافة هذا العميل إلى قائمة العملاء المشتركين ومنحه عضوية؟',
              ),
              DropdownButtonFormField<CustomerKind>(
                initialValue: kind,
                decoration: const InputDecoration(
                  labelText: 'نوع العميل الموجود',
                ),
                items: [
                  for (final k in CustomerKind.values)
                    DropdownMenuItem(
                      value: k,
                      child: Text(customerKindLabelAr[k]!),
                    ),
                ],
                onChanged: (v) => set(() => kind = v ?? kind),
              ),
              SwitchListTile(
                title: const Text('العضوية مفعلة'),
                value: active,
                onChanged: (v) => set(() => active = v),
              ),
              SwitchListTile(
                title: const Text('أرشفة العرض دون حذف التعاملات'),
                value: archived,
                onChanged: (v) => set(() => archived = v),
              ),
              const Text(
                'يشترط حساب عميل موثق وطلب معتمد. العضوية لا تنشئ ائتمانًا أو خصمًا، ولا توقف تسجيل الدخول. تفعيل وإيقاف الحساب من إدارة المستخدمين بصلاحيتها.',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حفظ العضوية'),
          ),
        ],
      ),
    ),
  );
  if (confirmed != true || !context.mounted) {
    return;
  }
  String message;
  try {
    if (!identical(captured, ref.read(sessionProvider).asData?.value) ||
        company != ref.read(selectedCompanyProvider)) {
      throw StateError('membership_context_changed');
    }
    await ref
        .read(customerMembershipRepositoryProvider)
        .save(
          '${customer['id']}',
          kind: kind,
          archived: archived,
          active: active,
        );
    message = 'حُفظت العضوية، وتظهر رسالة التفعيل للعميل في حسابي. لم تتغير كلمة مروره أو معاملاته.';
  } catch (e) {
    message = e.toString().contains('credit_approval_required')
        ? 'العضوية الآجلة تحتاج موافقة ائتمان قائمة؛ لم تُحفظ.'
        : e.toString().contains('verified_customer_account_required')
        ? 'يلزم ربط حساب عميل موثق أولًا؛ معرفة الهاتف لا تكفي. لم تُحفظ عضوية.'
        : 'لم تُحفظ العضوية. راجع صلاحية الإدارة والشركة والحساب ووجود طلب معتمد.';
  }
  if (context.mounted) {
    showAutoSnack(context, message);
  }
}

class CustomerDirectoryPanel extends ConsumerStatefulWidget {
  const CustomerDirectoryPanel({super.key});
  @override
  ConsumerState<CustomerDirectoryPanel> createState() => _DirectoryState();
}

class _DirectoryState extends ConsumerState<CustomerDirectoryPanel> {
  String query = '';
  bool archived = false;
  Future<void> _archive(Map<String, dynamic> customer, bool value) async {
    final actor = ref.read(sessionProvider).asData?.value,
        company = ref.read(selectedCompanyProvider);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(value ? 'أرشفة العميل' : 'إلغاء الأرشفة'),
        content: const Text(
          'هذا تغيير للعرض فقط. لا يحذف سجل العميل أو طلباته أو أرصدته ولا يوقف الدخول.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('تأكيد'),
          ),
        ],
      ),
    );
    if (ok != true ||
        !mounted ||
        !identical(ref.read(sessionProvider).asData?.value, actor) ||
        ref.read(selectedCompanyProvider) != company) {
      return;
    }
    try {
      await ref
          .read(customerMembershipRepositoryProvider)
          .archive('${customer['id']}', value);
    } catch (_) {
      if (mounted) {
        showAutoSnack(context, 'لم تتغير الأرشفة؛ راجع الحساب والشركة والصلاحية.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(sessionProvider).asData?.value;
    final company = ref.watch(selectedCompanyProvider);
    if (user == null ||
        !user.isLocalOnly ||
        company == null ||
        !user.hasPermissionFor(company, 'users:manage') ||
        !user.hasPermissionFor(company, 'screen:customers') ||
        !user.hasPermissionFor(company, 'accounting:read')) {
      return const SizedBox.shrink();
    }
    return Card(
      child: ExpansionTile(
        title: const Text('دليل العملاء والعضويات — محلي'),
        leading: const Icon(Icons.people_alt_outlined),
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              decoration: const InputDecoration(
                labelText: 'بحث بالاسم أو الهاتف أو المعرف',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (value) =>
                  setState(() => query = value.trim().toLowerCase()),
            ),
          ),
          SwitchListTile(
            title: const Text('عرض المؤرشفين'),
            value: archived,
            onChanged: (v) => setState(() => archived = v),
          ),
          ref
              .watch(customerDirectoryProvider)
              .when(
                loading: () => const LinearProgressIndicator(),
                error: (_, _) => TextButton(
                  onPressed: () => ref.invalidate(customerDirectoryProvider),
                  child: const Text('إعادة تحميل الدليل'),
                ),
                data: (rows) {
                  final visible = rows
                      .where(
                        (c) =>
                            (((c['archival'] as Map?)?['archived'] ??
                                        (c['membership']
                                            as Map?)?['archived']) ==
                                    true) ==
                                archived &&
                            ['name', 'display_name', 'phone', 'public_id'].any(
                              (k) =>
                                  '${c[k] ?? ''}'.toLowerCase().contains(query),
                            ),
                      )
                      .toList();
                  return Column(
                    children: [
                      if (visible.isEmpty)
                        const ListTile(
                          title: Text('لا توجد نتائج في هذه الشركة.'),
                        ),
                      for (final c in visible)
                        ListTile(
                          title: Text(
                            '${c['name'] ?? c['display_name'] ?? ''}',
                          ),
                          subtitle: Text(
                            '${c['phone'] ?? ''} · ${c['public_id'] ?? ''}',
                          ),
                          trailing: IconButton(
                            tooltip: archived
                                ? 'إلغاء أرشفة العميل'
                                : 'أرشفة العميل دون حذف السجل',
                            icon: Icon(
                              archived
                                  ? Icons.unarchive_outlined
                                  : Icons.archive_outlined,
                            ),
                            onPressed: () => _archive(c, !archived),
                          ),
                          onTap: () => showModalBottomSheet<void>(
                            context: context,
                            isScrollControlled: true,
                            useSafeArea: true,
                            builder: (_) => SizedBox(
                              height: MediaQuery.sizeOf(context).height * .85,
                              child: CustomerProfileSheet(
                                customerId: '${c['id']}',
                                companyId: company,
                                actorId: user.id,
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
          if (PermissionPolicy.route(
            user,
            '/admin/collections',
            companyId: company,
          ))
            ListTile(
              leading: const Icon(Icons.account_balance_wallet_outlined),
              title: const Text('المديونية والمسدد والمتبقي والتحصيل'),
              subtitle: const Text(
                'من التقارير والسندات القائمة؛ لا تجمع عملات مختلفة.',
              ),
              onTap: () => context.push('/admin/collections'),
            ),
          if (PermissionPolicy.route(
            user,
            '/admin/reports',
            companyId: company,
          ))
            ListTile(
              leading: const Icon(Icons.assessment_outlined),
              title: const Text('تقارير الطلبات والمشتريات والعملاء'),
              onTap: () => context.push('/admin/reports'),
            ),
          if (PermissionPolicy.route(user, '/admin/users', companyId: company))
            ListTile(
              leading: const Icon(Icons.admin_panel_settings_outlined),
              title: const Text('تفعيل أو إيقاف الحساب والصلاحيات'),
              subtitle: const Text(
                'من إدارة المستخدمين القائمة؛ الأرشفة لا تحذف السجل.',
              ),
              onTap: () => context.push('/admin/users'),
            ),
        ],
      ),
    );
  }
}
