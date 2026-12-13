import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import 'customer_membership_repository.dart';
import 'customer_directory_panel.dart';

class CustomerMembershipOffer extends ConsumerWidget {
  const CustomerMembershipOffer({required this.order, super.key});
  final Map<String, dynamic> order;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider).asData?.value;
    final company = ref.watch(selectedCompanyProvider);
    final customerId = '${order['customer_id'] ?? ''}';
    if (company == null ||
        user == null ||
        !user.isLocalOnly ||
        user.isGuest ||
        !user.isActive ||
        user.mustChangePassword ||
        !user.hasPermissionFor(company, 'users:manage') ||
        !user.hasPermissionFor(company, 'screen:customers') ||
        !CustomerMembershipRepository.eligibleOrder(order, company, customerId)) {
      return const SizedBox.shrink();
    }
    final rows = ref.watch(customerDirectoryProvider).asData?.value;
    final customer = rows?.where((c) => c['id'] == customerId).firstOrNull;
    if (customer == null || customer['membership'] != null) {
      return const SizedBox.shrink();
    }
    return Card(
      child: ListTile(
        leading: const Icon(Icons.card_membership),
        title: const Text(
          'هل ترغب في إضافة هذا العميل إلى قائمة العملاء المشتركين ومنحه عضوية؟',
        ),
        subtitle: const Text(
          'يتطلب حسابًا موثقًا واختيار النوع الموجود، دون كلمة مرور افتراضية.',
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => editCustomerMembership(context, ref, customer),
      ),
    );
  }
}
