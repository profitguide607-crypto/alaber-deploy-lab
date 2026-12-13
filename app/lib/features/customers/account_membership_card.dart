import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import 'customer_registration.dart';

class AccountMembershipCard extends ConsumerWidget {
  const AccountMembershipCard({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider).asData?.value;
    final company = ref.watch(selectedCompanyProvider);
    final db = ref.watch(localDatabaseProvider).asData?.value;
    if (user == null ||
        !user.isLocalOnly ||
        user.isGuest ||
        !user.isActive ||
        user.mustChangePassword ||
        company == null ||
        db == null) {
      return const SizedBox.shrink();
    }
    final memberships = LocalEntityStore(db)
        .listScoped('customer_membership', company)
        .where(
          (m) =>
              m['company_id'] == company &&
              m['account_id'] == user.id &&
              m['active'] == true &&
              m['archived'] != true,
        )
        .toList();
    if (memberships.length != 1) return const SizedBox.shrink();
    final kind = CustomerKind.values
        .where((k) => k.name == memberships.single['kind'])
        .firstOrNull;
    if (kind == null) return const SizedBox.shrink();
    return Card(
      child: ListTile(
        leading: const Icon(Icons.verified_outlined),
        title: const Text(
          'مرحبًا بك، تم تفعيل عضويتك ضمن عملاء المتجر المشتركين.',
        ),
        subtitle: Text(
          '${customerKindLabelAr[kind]} — كلمة مرورك لم تتغير. يمكنك تغييرها بأمان من حسابي.',
        ),
        onTap: () => context.push('/change-password'),
      ),
    );
  }
}
