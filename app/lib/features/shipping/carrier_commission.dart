import 'dart:convert';

import '../../core/database/local_entity_store.dart';
import '../../core/database/local_database.dart';
import '../accounting/local_journal.dart';
import '../accounting/local_sales_accounting.dart';
import '../accounting/payment_destination_store.dart';
import '../orders/order_routing.dart';
import 'local_partner_service.dart';

/// Integer arithmetic only; no network, FX conversion or automatic cash payout.
abstract final class CarrierCommission {
  static const contractType = 'local_carrier_contract';
  static const settlementType = 'local_carrier_accrual';

  static int amount({required int flat, required int bps, required int basis}) {
    if (flat < 0 || bps < 0 || bps > 10000 || basis < 0) {
      throw StateError('carrier_amount_invalid');
    }
    final result =
        BigInt.from(flat) +
        (BigInt.from(basis) * BigInt.from(bps) + BigInt.from(5000)) ~/
            BigInt.from(10000);
    if (result > BigInt.from(9007199254740991)) {
      throw StateError('carrier_amount_overflow');
    }
    return result.toInt();
  }

  static Map<String, dynamic> bind(
    LocalEntityStore store,
    String company,
    String orderId,
    String partnerId,
    String actor,
  ) {
    final order = OrderRouting.resolve(store, company, orderId).row;
    if (order['recognition_policy'] != 'on_receipt_v1') {
      throw StateError('carrier_local_receipt_policy_required');
    }
    if (!{'approved', 'preparing'}.contains(order['status'])) {
      throw StateError('carrier_bind_before_shipping_only');
    }
    if (store.get(settlementType, '$company:$orderId') != null) {
      throw StateError('carrier_already_accrued');
    }
    final carrier = store.get(LocalPartnerService.type, partnerId);
    final invoice = LocalSalesAccounting(store).invoice(company, orderId);
    if (carrier == null ||
        carrier['kind'] != 'carrier' ||
        carrier['company_id'] != company ||
        carrier['active'] != true ||
        invoice == null ||
        invoice['status'] == 'void' ||
        invoice['invoice_hold'] == true ||
        carrier['currency'] != invoice['currency']) {
      throw StateError('carrier_contract_invalid');
    }
    final basis = carrier['basis'] == 'products'
        ? invoice['net_products_minor']
        : carrier['basis'] == 'delivery'
        ? invoice['net_delivery_minor']
        : 0;
    if (basis is! int || basis < 0) throw StateError('carrier_basis_invalid');
    final snapshot = jsonDecode(jsonEncode(carrier)) as Map<String, dynamic>;
    final row = <String, dynamic>{
      'id': '$company:$orderId',
      'company_id': company,
      'order_id': orderId,
      'partner_id': partnerId,
      'currency': invoice['currency'],
      'agreement': snapshot,
      'basis_minor': basis,
      'amount_minor': amount(
        flat: carrier['flat_minor'] as int,
        bps: carrier['rate_bps'] as int,
        basis: basis,
      ),
      'actor_id': actor,
      'bound_at': DateTime.now().toUtc().toIso8601String(),
    };
    store.database.transaction(() {
      store.put(type: contractType, id: row['id'], payload: row);
      store.put(
        type: 'audit_event',
        id: 'carrier-bind:${row['id']}:${row['bound_at']}',
        payload: {...row, 'action': 'carrier_agreement_bound'},
      );
    });
    return row;
  }

  /// Called inside the existing receipt transaction, after customer_receipt exists.
  static void accrueAtReceipt(
    LocalEntityStore store,
    String company,
    String orderId,
  ) {
    final key = '$company:$orderId';
    final contract = store.get(contractType, key);
    if (contract == null) return; // Existing orders do not acquire new fees.
    final prior = store.get(settlementType, key);
    if (prior != null) {
      if (prior['contract_json'] != jsonEncode(contract)) {
        throw StateError('carrier_idempotency_conflict');
      }
      return;
    }
    final receipt = store.get('customer_receipt', key);
    if (receipt == null ||
        receipt['company_id'] != company ||
        receipt['order_id'] != orderId ||
        contract['company_id'] != company ||
        contract['order_id'] != orderId) {
      throw StateError('carrier_receipt_required');
    }
    final agreement = Map<String, dynamic>.from(contract['agreement'] as Map);
    final currency = '${contract['currency']}';
    final invoice = LocalSalesAccounting(store).invoice(company, orderId);
    if (invoice == null ||
        invoice['currency'] != currency ||
        invoice['status'] == 'void') {
      throw StateError('carrier_invoice_changed');
    }
    final basis = agreement['basis'] == 'products'
        ? invoice['net_products_minor']
        : agreement['basis'] == 'delivery'
        ? invoice['net_delivery_minor']
        : 0;
    if (basis != contract['basis_minor'] || agreement['currency'] != currency) {
      throw StateError('carrier_basis_changed');
    }
    final total = amount(
      flat: agreement['flat_minor'] as int,
      bps: agreement['rate_bps'] as int,
      basis: basis as int,
    );
    if (total != contract['amount_minor']) {
      throw StateError('carrier_amount_changed');
    }
    final selected = <Map<String, dynamic>>[];
    for (final spec in [
      ('ledger_id', 'ledger_code', 'liability'),
      ('expense_id', 'expense_code', 'expense'),
    ]) {
      final account = store.get('ledger_account', '${agreement[spec.$1]}');
      if (account == null ||
          account['_company'] != company ||
          account['account_type'] != spec.$3 ||
          account['code'] != agreement[spec.$2] ||
          !(account['is_active'] == true || account['is_active'] == 1) ||
          !(account['is_posting'] == true || account['is_posting'] == 1) ||
          !paymentCurrencyCodes(
            account['currencies'] ??
                account['supported_currencies'] ??
                account['currency'],
          ).contains(currency)) {
        throw StateError('carrier_posting_account_changed');
      }
      selected.add(account);
    }
    final journalId = 'carrier-commission:$key';
    store.database.transaction(() {
      if (total > 0) {
        LocalSalesAccounting(store).post(
          JournalEntry(
            id: journalId,
            companyId: company,
            currency: currency,
            memo:
                'استحقاق خدمة توصيل عند تأكيد الاستلام — ${agreement['name']}',
            bookedAt: DateTime.now().toUtc(),
            lines: [
              JournalLine(account: '${selected[1]['code']}', debit: total),
              JournalLine(account: '${selected[0]['code']}', credit: total),
            ],
          ),
        );
      }
      final row = <String, dynamic>{
        'id': key,
        'company_id': company,
        'order_id': orderId,
        'partner_id': contract['partner_id'],
        'currency': currency,
        'amount_minor': total,
        'journal_id': total > 0 ? journalId : null,
        'contract_json': jsonEncode(contract),
        'created_at': DateTime.now().toUtc().toIso8601String(),
        'cash_paid_minor': 0,
      };
      store.put(type: settlementType, id: key, payload: row);
      store.put(
        type: 'audit_event',
        id: 'carrier-accrual:$key',
        payload: {
          ...row,
          'action': 'carrier_service_accrued',
          'actor_id': receipt['actor_id'],
        },
      );
    });
  }
}
