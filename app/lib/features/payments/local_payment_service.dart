import '../../core/database/repository_write_scope.dart';

import 'dart:convert';

import 'payment_proof_input.dart';
import 'payment_destination_projection.dart';
import '../../core/routing/app_preferences.dart';
import '../accounting/payment_destination_store.dart' show paymentCurrencyCodes;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/session/session_providers.dart';
import '../auth/auth_repository.dart';
import '../accounting/local_sales_accounting.dart';

part 'local_payment_checkout.dart';
part 'local_payment_scope.dart';
part 'local_payment_verification.dart';

/// Local adapter for the existing payment-method/proof contracts. Provider
/// callbacks never imply approval; only an authorized review posts a receipt.
class _LocalPaymentImplementation {
  _LocalPaymentImplementation(this.ref);
  final Ref ref;
  void notifyChanged() =>
      ref.read(paymentDataRevisionProvider.notifier).changed();
  Future<LocalEntityStore> get store async =>
      LocalEntityStore(await ref.read(localDatabaseProvider.future));
  Future<bool> isLocal(String company) async {
    if (ref.read(sessionProvider).asData?.value?.isLocalOnly != true) {
      return false;
    }
    final row = (await store).get('company', company);
    return row?['local_only'] == true || row?['local_only'] == 1;
  }

  Future<SessionUser> user(String company, {String? permission}) async {
    var user = ref.read(sessionProvider).asData?.value;
    if (user != null && user.isLocalOnly && !user.isGuest) {
      final row = (await store).get('session_user', user.id);
      if (row == null) throw StateError('permission_denied');
      user = SessionUser.fromJson(row);
    }
    if (user == null ||
        !user.isActive ||
        user.mustChangePassword ||
        (permission != null &&
            (user.isGuest || !user.hasPermissionFor(company, permission))) ||
        (permission == null &&
            !user.hasPermissionFor(company, 'catalog:read'))) {
      throw StateError('permission_denied');
    }
    return user;
  }

  Future<List<Map<String, dynamic>>> methods(
    String company, {
    bool admin = false,
  }) async {
    await user(company, permission: admin ? 'companies:manage' : null);
    final local = await store;
    final rows = local
        .list('payment_method')
        .where((r) => r['company_id'] == company);
    return [
      for (final row in rows)
        if (admin ||
            (row['is_active'] == true &&
                _destinationPublished(local, company, row)))
          {
            if (admin) ...row,
            'id': row['id'],
            'transfer_type': row['transfer_type'],
            'public_label': row['public_label'],
            'public_instructions': row['public_instructions'],
            'currency': row['currency'],
            ...PaymentDestinationProjection.display(
              row,
              local.get(
                '${row['destination_type']}',
                '$company:${row['destination_id']}',
              ),
            ),
          },
    ];
  }

  bool _destinationPublished(
    LocalEntityStore local,
    String company,
    Map<String, dynamic> method,
  ) {
    final destination = local.get(
      '${method['destination_type']}',
      '$company:${method['destination_id']}',
    );
    if (destination == null ||
        (destination['_company'] ?? destination['company_id']) != company ||
        !(destination['is_active'] == true || destination['is_active'] == 1)) {
      return false;
    }
    final ledger = local.get(
      'ledger_account',
      '${destination['ledger_account_id'] ?? destination['ledgerAccountId']}',
    );
    return ledger != null &&
        ledger['_company'] == company &&
        (ledger['is_active'] == true || ledger['is_active'] == 1) &&
        (ledger['is_posting'] == true || ledger['is_posting'] == 1) &&
        ledger['account_type'] == 'asset' &&
        paymentCurrencyCodes(
          ledger['currencies'] ??
              ledger['supported_currencies'] ??
              ledger['currency'],
        ).contains(method['currency']) &&
        (destination['supported_currencies'] == null ||
            paymentCurrencyCodes(destination['supported_currencies'])
                .contains(method['currency']));
  }

  Future<void> createMethod(String company, Map<String, dynamic> input) async {
    await user(company, permission: 'companies:manage');
    final local = await store;
    final type = input['transferType'];
    if (!{'bank_transfer', 'wallet_transfer'}.contains(type)) {
      throw StateError('payment_destination_invalid');
    }
    final destinationType = type == 'bank_transfer'
        ? 'bank_account'
        : 'wallet_account';
    final id =
        input[type == 'bank_transfer' ? 'bankAccountId' : 'walletAccountId'];
    final destinations = local
        .list(destinationType)
        .where(
          (r) =>
              r['id'] == id &&
              (r['_company'] ?? r['company_id']) == company &&
              r['is_active'] == true,
        )
        .toList();
    if (destinations.length != 1) {
      throw StateError('payment_destination_invalid');
    }
    final destination = destinations.single;
    final ledger = local.get(
      'ledger_account',
      '${destination['ledger_account_id']}',
    );
    if (ledger == null ||
        ledger['_company'] != company ||
        !(ledger['is_active'] == 1 || ledger['is_active'] == true) ||
        !(ledger['is_posting'] == 1 || ledger['is_posting'] == true)) {
      throw StateError('payment_ledger_required');
    }
    final currency = '${input['currency'] ?? ''}'.trim().toUpperCase();
    if (!paymentCurrencyCodes(
      ledger['currencies'] ??
          ledger['supported_currencies'] ??
          ledger['currency'],
    ).contains(currency)) {
      throw StateError('payment_currency_mismatch');
    }
    if ('${input['publicLabel'] ?? ''}'.trim().isEmpty) {
      throw StateError('payment_account_fields_required');
    }
    if (local
        .list('payment_method')
        .any(
          (m) =>
              m['company_id'] == company &&
              m['destination_type'] == destinationType &&
              m['destination_id'] == id &&
              m['currency'] == currency &&
              m['is_active'] == true,
        )) {
      throw StateError('payment_method_duplicate');
    }
    final methodId = 'method-${DateTime.now().microsecondsSinceEpoch}';
    local.put(
      type: 'payment_method',
      id: '$company:$methodId',
      payload: {
        'id': methodId,
        'company_id': company,
        'transfer_type': type,
        'public_label': input['publicLabel'],
        'public_instructions': input['publicInstructions'],
        'currency': currency,
        'is_active': true,
        'destination_type': destinationType,
        'destination_id': id,
        'app_url': destination['appUrl'] ?? destination['app_url'],
        'store_url': destination['storeUrl'] ?? destination['store_url'],
        'icon_url': destination['iconUrl'] ?? destination['icon_url'],
        'bank_account_id': input['bankAccountId'],
        'wallet_account_id': input['walletAccountId'],
        'bank_name': destination['bank_name'],
        'provider_name': destination['provider_name'],
        'destination_last4': destination['account_last4'],
      },
    );
    notifyChanged();
  }

  Future<void> setActive(String company, String id, bool active) async {
    await user(company, permission: 'companies:manage');
    final local = await store;
    final row = local.get('payment_method', '$company:$id');
    if (row == null) throw StateError('payment_method_not_found');
    local.put(
      type: 'payment_method',
      id: '$company:$id',
      payload: {...row, 'is_active': active},
    );
    notifyChanged();
  }

  Future<List<Map<String, dynamic>>> proofs(
    String company, {
    String? orderId,
    bool pending = false,
  }) async {
    final actor = await user(
      company,
      permission: pending ? 'payments:write' : null,
    );
    final local = await store;
    return local
        .list('payment_proof')
        .where(
          (r) =>
              r['company_id'] == company &&
              (pending
                  ? r['status'] == 'pending'
                  : r['owner_account_id'] == actor.id) &&
              (orderId == null || r['invoice_id'] == orderId),
        )
        .map((row) {
          if (!pending) return row;
          final destination = local.get(
            '${row['destination_type']}',
            '$company:${row['destination_id']}',
          );
          final ledger = destination == null
              ? null
              : local.get(
                  'ledger_account',
                  '${destination['ledger_account_id'] ?? destination['ledgerAccountId']}',
                );
          return {
            ...row,
            'destination_account':
                ledger == null || ledger['_company'] != company
                ? ''
                : '${ledger['code']} · ${ledger['name_ar']}',
          };
        })
        .toList();
  }

  Future<Map<String, dynamic>> submit(
    String company,
    String orderId,
    String methodId,
    String reference, {
    int? amountMinor,
    String senderAccount = '',
    String attachment = '',
  }) async {
    final actor = await user(company);
    final local = await store;
    final invoice = LocalSalesAccounting(local).invoice(company, orderId);
    if (invoice == null ||
        invoice['status'] == 'void' ||
        invoice['owner_account_id'] != actor.id ||
        (invoice['balance_minor'] as int) <= 0) {
      throw StateError('invoice_required');
    }
    final method = local.get('payment_method', '$company:$methodId');
    if (method == null ||
        method['company_id'] != company ||
        method['is_active'] != true ||
        !_destinationPublished(local, company, method) ||
        method['currency'] != invoice['currency']) {
      throw StateError('payment_method_not_found');
    }
    final amount = PaymentProofInput.amount(
      amountMinor,
      invoice['balance_minor'],
    );
    final destination = local.get(
      '${method['destination_type']}',
      '$company:${method['destination_id']}',
    );
    final policy = Map<String, dynamic>.from(
      (destination?['customer_display'] as Map?) ?? {},
    );
    final details = PaymentProofInput.details(
      policy,
      senderAccount: senderAccount,
      attachment: attachment,
    );
    final snapshot = jsonEncode(invoice), methodSnapshot = jsonEncode(method);
    await PaymentProofInput.verifyAttachment(attachment);
    if (snapshot !=
            jsonEncode(LocalSalesAccounting(local).invoice(company, orderId)) ||
        methodSnapshot !=
            jsonEncode(local.get('payment_method', '$company:$methodId')) ||
        jsonEncode(policy) !=
            jsonEncode(
              local.get(
                    '${method['destination_type']}',
                    '$company:${method['destination_id']}',
                  )?['customer_display'] ??
                  {},
            )) {
      throw StateError('payment_proof_context_changed');
    }
    PaymentProofInput.reference(reference);
    final all = local
        .list('payment_proof')
        .where((r) => r['company_id'] == company)
        .toList();
    if (all.any(
      (r) =>
          (r['invoice_id'] == orderId && r['status'] == 'pending') ||
          (r['method_id'] == methodId &&
              r['reference'] == reference.trim() &&
              r['status'] != 'rejected'),
    )) {
      throw StateError('payment_duplicate');
    }
    final id = 'proof-${DateTime.now().microsecondsSinceEpoch}';
    final row = {
      'id': id,
      'invoice_id': orderId,
      'company_id': company,
      'owner_account_id': actor.id,
      'customer_id': invoice['customer_id'],
      'method_id': methodId,
      'public_label': method['public_label'],
      'reference': reference.trim(),
      'amount_minor': amount,
      ...details,
      'currency': invoice['currency'],
      'status': 'pending',
      'destination_type': method['destination_type'],
      'destination_id': method['destination_id'],
      'submitted_at': DateTime.now().toUtc().toIso8601String(),
    };
    local.put(type: 'payment_proof', id: '$company:$id', payload: row);
    notifyChanged();
    return row;
  }

  Future<void> review(
    String company,
    String id,
    String decision,
    String? reason, {
    bool verifiedReceived = false,
    String receivedReference = '',
  }) async {
    final actor = await user(company, permission: 'payments:write');
    final local = await store;
    final row = local.get('payment_proof', '$company:$id');
    if (row == null) throw StateError('payment_proof_not_found');
    PaymentProofInput.requireIndependentReviewer(row, actor.id);
    if (!{'accepted', 'rejected'}.contains(decision)) {
      throw StateError('payment_decision_invalid');
    }
    final target = decision == 'accepted' ? 'accepted' : 'rejected';
    if (row['status'] == target) return;
    if (row['status'] != 'pending') {
      throw StateError('payment_already_reviewed');
    }
    if (decision == 'rejected' && (reason?.trim().length ?? 0) < 2) {
      throw StateError('rejection_reason_required');
    }
    local.database.transaction(() {
      final receipt = decision == 'accepted'
          ? _postVerifiedTransfer(
              local,
              company,
              row,
              actor,
              verifiedReceived: verifiedReceived,
              receivedReference: receivedReference,
            )
          : null;
      final updated = {
        ...row,
        if (receipt != null) ...{
          'received_reference': receivedReference.trim(),
          'verified_received': true,
          'receipt_id': receipt['receipt_id'],
          'collection_id': receipt['id'],
          'verification_contract': 'manual_company_statement_v1',
        },
        'status': target,
        'review_reason': reason,
        'reviewed_by': actor.id,
        'reviewed_at': DateTime.now().toUtc().toIso8601String(),
      };
      local.put(type: 'payment_proof', id: '$company:$id', payload: updated);
      if (decision == 'rejected') {
        for (final record in local.database.entityRecords('order')) {
          if (record['deleted'] == 1) continue;
          final entityId = '${record['entity_id']}';
          final order = local.get('order', entityId);
          if (order?['id'] == row['invoice_id'] &&
              order?['company_id'] == company &&
              order?['payment_status'] == 'awaiting_review') {
            local.put(
              type: 'order',
              id: entityId,
              payload: {
                ...order!,
                'payment_status':
                    LocalSalesAccounting(local).invoice(
                      company,
                      '${row['invoice_id']}',
                    )?['payment_status'] ??
                    'unpaid',
              },
            );
          }
        }
      }
      local.put(
        type: 'audit_event',
        id: 'proof:$company:$id',
        payload: updated,
      );
      local.put(
        type: 'notification',
        id: '$company:proof:$id',
        payload: {
          'id': 'proof:$id',
          'company_id': company,
          '_company': company,
          'recipient_id': row['owner_account_id'],
          'type': 'payment_review',
          'title_ar': 'مراجعة الدفع',
          'title_en': 'Payment review',
          'body_ar': decision == 'accepted'
              ? 'تم اعتماد إثبات الدفع'
              : 'تم رفض إثبات الدفع',
          'body_en': decision == 'accepted'
              ? 'Payment proof accepted'
              : 'Payment proof rejected',
          'status': 'unread',
          'action_path': '/orders/${row['invoice_id']}',
          'created_at': DateTime.now().toUtc().toIso8601String(),
        },
      );
    });
    notifyChanged();
  }
}

class PaymentDataRevision extends Notifier<int> {
  @override
  int build() => 0;
  void changed() => state++;
}

final paymentDataRevisionProvider = NotifierProvider<PaymentDataRevision, int>(
  PaymentDataRevision.new,
);
final localPaymentServiceProvider = Provider(LocalPaymentService.new);
