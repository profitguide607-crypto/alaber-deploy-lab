import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'local_payment_service.dart';
import '../../core/session/session_providers.dart';

class AdminPaymentMethod {
  const AdminPaymentMethod({
    required this.id,
    required this.transferType,
    required this.label,
    required this.instructions,
    required this.currency,
    required this.isActive,
    required this.bankAccountId,
    required this.walletAccountId,
    required this.destinationName,
    required this.last4,
  });
  final String id,
      transferType,
      label,
      instructions,
      currency,
      destinationName,
      last4;
  final bool isActive;
  final String? bankAccountId, walletAccountId;
  factory AdminPaymentMethod.fromJson(
    Map<String, dynamic> j,
  ) => AdminPaymentMethod(
    id: '${j['id']}',
    transferType: '${j['transfer_type']}',
    label: '${j['public_label']}',
    instructions: '${j['public_instructions']}',
    currency: '${j['currency']}',
    isActive: j['is_active'] == 1 || j['is_active'] == true,
    bankAccountId: j['bank_account_id']?.toString(),
    walletAccountId: j['wallet_account_id']?.toString(),
    destinationName:
        '${j['destination_name'] ?? j['bank_name'] ?? j['provider_name'] ?? ''}',
    last4: '${j['destination_last4'] ?? ''}',
  );
}

class AdminPaymentMethodsRepository {
  AdminPaymentMethodsRepository(this.ref);
  final Ref ref;
  Future<List<AdminPaymentMethod>> list(String companyId) async {
    final local = ref.read(localPaymentServiceProvider);
    if (await local.isLocal(companyId)) {
      return (await local.methods(
        companyId,
        admin: true,
      )).map(AdminPaymentMethod.fromJson).toList();
    }
    final r = await ref
        .read(dioProvider)
        .get<List<dynamic>>('/companies/$companyId/payment-methods/admin');
    return (r.data ?? const [])
        .whereType<Map>()
        .map((e) => AdminPaymentMethod.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  Future<void> create(String companyId, Map<String, dynamic> data) async {
    final local = ref.read(localPaymentServiceProvider);
    if (await local.isLocal(companyId)) {
      return local.createMethod(companyId, data);
    }
    await ref
        .read(dioProvider)
        .post('/companies/$companyId/payment-methods', data: data);
  }

  Future<void> setActive(String companyId, String id, bool active) async {
    final local = ref.read(localPaymentServiceProvider);
    if (await local.isLocal(companyId)) {
      return local.setActive(companyId, id, active);
    }
    await ref
        .read(dioProvider)
        .patch(
          '/companies/$companyId/payment-methods/$id/status',
          data: {'isActive': active},
        );
  }
}

final adminPaymentMethodsRepositoryProvider = Provider(
  (ref) => AdminPaymentMethodsRepository(ref),
);
final adminPaymentMethodsProvider =
    FutureProvider.family<List<AdminPaymentMethod>, String>(
      (ref, id) => ref.read(adminPaymentMethodsRepositoryProvider).list(id),
    );
