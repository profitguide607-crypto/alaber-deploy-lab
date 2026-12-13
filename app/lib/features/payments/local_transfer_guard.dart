import '../../core/database/local_entity_store.dart';
import '../accounting/local_sales_accounting.dart';
import '../catalog/engine/catalog_stock.dart';
import 'verified_transfer_evidence.dart';

/// A transfer claim or screenshot cannot authorize approval/preparation/shipping.
/// This gate requires the linked collection, voucher AND balanced posted journal.
abstract final class LocalTransferGuard {
  static void assertVerified(
    LocalEntityStore store,
    Map<String, dynamic> order,
  ) {
    if (!{
      'bank',
      'wallet',
      'bank_transfer',
      'wallet_transfer',
    }.contains(order['payment_method'])) {
      return;
    }
    final company = '${order['company_id']}', id = '${order['id']}';
    final invoice = LocalSalesAccounting(store).invoice(company, id);
    if (invoice == null ||
        invoice['status'] == 'void' ||
        invoice['invoice_hold'] == true ||
        invoice['balance_minor'] != 0 ||
        invoice['currency'] != order['currency']) {
      throw StateError('order_verified_transfer_required');
    }
    final proofs = store
        .list('payment_proof')
        .where(
          (p) =>
              p['company_id'] == company &&
              p['invoice_id'] == id &&
              p['status'] == 'accepted' &&
              p['currency'] == invoice['currency'] &&
              (order['payment_method_id'] == null ||
                  p['method_id'] == order['payment_method_id']),
        )
        .toList();
    var verified = BigInt.zero;
    final seen = <String>{};
    for (final proof in proofs) {
      final operation = 'proof:${proof['id']}';
      if (!seen.add(operation)) {
        throw StateError('order_payment_evidence_duplicate');
      }
      final collection = store.get('local_collection', '$company:$operation');
      final voucher = store.get(
        'receipt_voucher',
        '$company:invoice:$operation',
      );
      final journalId = 'payment:$company:$operation';
      final journal = store.get(StockBook.journalType, journalId);
      final amount = VerifiedTransferEvidence.validate(
        order: order,
        proof: proof,
        collection: collection,
        voucher: voucher,
        journal: journal,
      );
      verified += BigInt.from(amount);
    }
    if (proofs.isEmpty ||
        invoice['paid_minor'] is! int ||
        verified != BigInt.from(invoice['paid_minor'] as int)) {
      throw StateError('order_verified_transfer_required');
    }
  }
}
