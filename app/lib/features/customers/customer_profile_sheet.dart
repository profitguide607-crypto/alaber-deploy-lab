import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/authorization/permission_policy.dart';
import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import 'customer_directory_panel.dart';
import '../auth/auth_repository.dart';

class CustomerProfileSheet extends ConsumerWidget {
  const CustomerProfileSheet({
    required this.customerId,
    required this.companyId,
    required this.actorId,
    super.key,
  });
  final String customerId, companyId, actorId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider).asData?.value;
    final company = ref.watch(selectedCompanyProvider);
    final db = ref.watch(localDatabaseProvider).asData?.value;
    if (user == null ||
        user.id != actorId ||
        company != companyId ||
        !user.isActive ||
        user.mustChangePassword ||
        !user.isLocalOnly ||
        db == null ||
        !user.hasPermissionFor(companyId, 'users:manage') ||
        !user.hasPermissionFor(companyId, 'screen:customers') ||
        !user.hasPermissionFor(companyId, 'accounting:read')) {
      return const Center(
        child: Text('تغير الحساب أو الشركة أو الصلاحية؛ أعد فتح ملف العميل.'),
      );
    }
    final store = LocalEntityStore(db);
    final liveRow = store.get('session_user', actorId);
    final live = liveRow == null ? null : SessionUser.fromJson(liveRow);
    if (live == null ||
        !live.isActive ||
        live.mustChangePassword ||
        !live.hasPermissionFor(companyId, 'users:manage') ||
        !live.hasPermissionFor(companyId, 'screen:customers') ||
        !live.hasPermissionFor(companyId, 'accounting:read')) {
      return const Center(child: Text('لم تعد لديك صلاحية عرض ملف العميل.'));
    }
    final customer = store.get('customer', customerId);
    if (customer == null || customer['company_id'] != companyId) {
      return const Center(child: Text('العميل غير متاح في هذه الشركة.'));
    }
    final membership = store.getScoped(
      'customer_membership',
      companyId,
      customerId,
    );
    final orders = live.hasPermissionFor(companyId, 'orders:read:any')
        ? store
              .list('order')
              .where(
                (o) =>
                    o['company_id'] == companyId &&
                    o['customer_id'] == customerId,
              )
              .toList()
        : <Map<String, dynamic>>[];
    void open(String path) {
      final live = ref.read(sessionProvider).asData?.value;
      if (ref.read(selectedCompanyProvider) == companyId &&
          live?.id == actorId &&
          live?.mustChangePassword == false &&
          PermissionPolicy.screen(live, path, companyId: companyId)) {
        final router = GoRouter.of(context);
        Navigator.pop(context);
        router.push(path);
      }
    }

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          ListTile(
            leading: const Icon(Icons.person_outline),
            title: Text(
              '${customer['name'] ?? customer['display_name'] ?? ''}',
            ),
            subtitle: Text('${customer['public_id'] ?? customerId}'),
            trailing: IconButton(
              tooltip: 'إغلاق',
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.pop(context),
            ),
          ),
          SelectableText('الهاتف: ${customer['phone'] ?? 'غير مسجل'}'),
          SelectableText('البريد: ${customer['email'] ?? 'غير مسجل'}'),
          Text('نوع العميل: ${customer['kind'] ?? 'غير موثق'}'),
          Text('أهلية الائتمان: ${customer['credit_status'] ?? 'غير معتمدة'}'),
          Text(
            customer['owner_account_id'] == null
                ? 'الحساب غير مربوط؛ لا يتم إنشاء هوية من رقم الهاتف.'
                : 'يوجد معرف حساب مرتبط؛ يعاد التحقق منه عند تغيير العضوية.',
          ),
          Text(
            'حالة العضوية: ${membership == null
                ? 'غير مفعلة'
                : membership['archived'] == true
                ? 'مؤرشفة للعرض'
                : membership['active'] == true
                ? 'مفعلة'
                : 'موقوفة المزايا'}',
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            icon: const Icon(Icons.card_membership),
            label: const Text('إدارة العضوية والأرشفة'),
            onPressed: () => editCustomerMembership(context, ref, {
              ...customer,
              'membership': membership,
            }),
          ),
          const Divider(),
          const Text('سجل الطلبات — من المصدر المحلي الحالي'),
          if (!user.hasPermissionFor(companyId, 'orders:read:any'))
            const Text('يلزم تصريح قراءة طلبات العملاء لعرض هذا القسم.'),
          if (user.hasPermissionFor(companyId, 'orders:read:any') &&
              orders.isEmpty)
            const Text('لا توجد طلبات محلية لهذا العميل في هذه الشركة.'),
          for (final order in orders)
            ListTile(
              title: Text('طلب ${order['order_number'] ?? order['id']}'),
              subtitle: Text(
                '${order['status'] ?? ''} · ${order['created_at'] ?? ''}',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () =>
                  open('/orders/${Uri.encodeComponent('${order['id']}')}'),
            ),
          const Divider(),
          const Text(
            'التقارير والعمليات من شاشاتها القائمة، دون نسخ أرصدة أو جمع عملات.',
          ),
          if (PermissionPolicy.route(
            user,
            '/admin/collections',
            companyId: companyId,
          ))
            ListTile(
              title: const Text('المديونية والمسدد والمتبقي والتحصيل'),
              leading: const Icon(Icons.account_balance_wallet_outlined),
              onTap: () => open('/admin/collections'),
            ),
          if (PermissionPolicy.route(
            user,
            '/admin/reports',
            companyId: companyId,
          ))
            ListTile(
              title: const Text('تقارير العملاء والطلبات والمشتريات'),
              leading: const Icon(Icons.assessment_outlined),
              onTap: () => open('/admin/reports'),
            ),
          if (PermissionPolicy.route(
            user,
            '/admin/users',
            companyId: companyId,
          ))
            ListTile(
              title: const Text('تفعيل أو إيقاف الحساب والصلاحيات'),
              leading: const Icon(Icons.admin_panel_settings_outlined),
              onTap: () => open('/admin/users'),
            ),
          if (PermissionPolicy.screen(user, '/messages', companyId: companyId))
            ListTile(
              title: const Text('التواصل من الدردشة'),
              subtitle: const Text(
                'اختيار جهة اتصال مصرح بها؛ لا يُفتح سجل عميل بمعرفة الهاتف فقط.',
              ),
              leading: const Icon(Icons.forum_outlined),
              onTap: () => open('/messages'),
            ),
          const Text(
            'الخصومات والآجل من إعداداتهما وموافقاتهما؛ العضوية ليست خصمًا تلقائيًا ولا صلاحية إدارية.',
          ),
        ],
      ),
    );
  }
}
