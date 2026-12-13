import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/authorization/permission_policy.dart';
import '../../../core/routing/app_preferences.dart';
import '../../../core/session/session_providers.dart';
import '../domain/assistant_order_guidance.dart';
import 'assistant_avatar.dart';
import 'package:app/core/widgets/status_snack.dart';

class OrderAssistantGuidance extends ConsumerWidget {
  const OrderAssistantGuidance({required this.order, super.key});
  final Map<String, dynamic> order;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider).asData?.value;
    final company = '${order['company_id'] ?? ''}';
    if (company.isEmpty ||
        user == null ||
        !user.isActive ||
        user.mustChangePassword ||
        user.isGuest ||
        ref.watch(selectedCompanyProvider) != company ||
        (!user.isWorkspaceOwner && user.hasRoleFor(company, 'customer')) ||
        !user.hasPermissionFor(company, 'screen:assistant') ||
        !user.hasPermissionFor(company, 'screen:order-management')) {
      return const SizedBox.shrink();
    }
    final collect = PermissionPolicy.route(
      user,
      '/admin/collections',
      companyId: company,
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                AssistantAvatar(size: 28),
                SizedBox(width: 8),
                Text('الخطوة التالية — إرشاد فقط'),
              ],
            ),
            const SizedBox(height: 8),
            Text(orderNextStep(order)),
            if (!collect)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  collectionPermissionNotice,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            OutlinedButton.icon(
              icon: const Icon(Icons.account_balance_wallet_outlined),
              label: const Text('فتح شاشة التحصيل'),
              onPressed: () {
                final live = ref.read(sessionProvider).asData?.value;
                if (ref.read(selectedCompanyProvider) == company &&
                    live != null &&
                    !live.mustChangePassword &&
                    PermissionPolicy.route(
                      live,
                      '/admin/collections',
                      companyId: company,
                    )) {
                  context.push('/admin/collections');
                } else {
                  showAutoSnack(context, collectionPermissionNotice);
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}
