import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/payments/verified_transfer_evidence.dart';

// Structural evidence validation only: no database, API, posting engine, business
// transaction or generated journal is executed. Not accounting UI acceptance.
Map<String, dynamic> evidence() => {
  'order': {
    'id': 'o',
    'company_id': 'c',
    'owner_account_id': 'buyer',
    'customer_id': 'customer',
    'currency': 'YER',
    'payment_method': 'bank',
    'payment_method_id': 'method',
  },
  'proof': {
    'id': 'p',
    'company_id': 'c',
    'invoice_id': 'o',
    'owner_account_id': 'buyer',
    'customer_id': 'customer',
    'currency': 'YER',
    'method_id': 'method',
    'amount_minor': 1,
    'destination_type': 'bank_account',
    'destination_id': 'bank',
    'status': 'accepted',
    'verified_received': true,
    'verification_contract': 'manual_company_statement_v1',
    'received_reference': 'ref',
    'reviewed_by': 'reviewer',
    'receipt_id': 'invoice:proof:p',
    'collection_id': 'proof:p',
  },
  'collection': {
    'id': 'proof:p',
    'company_id': 'c',
    'order_id': 'o',
    'customer_id': 'customer',
    'currency': 'YER',
    'amount_minor': 1,
    'destination_type': 'bank_account',
    'destination_id': 'bank',
    'actor_id': 'reviewer',
    'receipt_id': 'invoice:proof:p',
  },
  'voucher': {
    'id': 'invoice:proof:p',
    'company_id': 'c',
    'order_id': 'o',
    'invoice_id': 'o',
    'customer_id': 'customer',
    'currency': 'YER',
    'amount_minor': 1,
    'destination_type': 'bank_account',
    'destination_id': 'bank',
    'actor_id': 'reviewer',
    'source': 'invoice',
    'journal_id': 'payment:c:proof:p',
    'destination_account': 'bank-ledger',
  },
  'journal': {
    'id': 'payment:c:proof:p',
    'company_id': 'c',
    'customer_id': 'customer',
    'currency': 'YER',
    'immutable': true,
    'total_debit': 1,
    'total_credit': 1,
    'lines': [
      {'account': 'bank-ledger', 'debit': 1, 'credit': 0},
      {'account': 'advances', 'debit': 0, 'credit': 1},
    ],
  },
};

int validate(Map<String, dynamic> e) => VerifiedTransferEvidence.validate(
  order: e['order'],
  proof: e['proof'],
  collection: e['collection'],
  voucher: e['voucher'],
  journal: e['journal'],
);

void main() {
  test('consistent linked evidence validates without mutating input', () {
    final e = evidence(), before = jsonEncode(evidence());
    expect(validate(e), 1);
    expect(jsonEncode(e), before);
  });
  final defects = <String, void Function(Map<String, dynamic>)>{
    'legacy accepted proof without verification': (e) =>
        e['proof'].remove('verified_received'),
    'wrong verification contract': (e) =>
        e['proof']['verification_contract'] = 'legacy',
    'self review': (e) => e['proof']['reviewed_by'] = 'buyer',
    'empty incoming statement reference': (e) =>
        e['proof']['received_reference'] = ' ',
    'wrong customer': (e) => e['proof']['customer_id'] = 'another',
    'wrong invoice': (e) => e['voucher']['invoice_id'] = 'another',
    'wrong company': (e) => e['voucher']['company_id'] = 'another',
    'wrong method': (e) => e['proof']['method_id'] = 'another',
    'wrong destination': (e) => e['collection']['destination_id'] = 'another',
    'wrong collection link': (e) => e['proof']['collection_id'] = 'another',
    'wrong receipt link': (e) => e['proof']['receipt_id'] = 'another',
    'wrong reviewer link': (e) => e['collection']['actor_id'] = 'another',
    'wrong journal link': (e) => e['voucher']['journal_id'] = 'another',
    'wrong journal identity': (e) => e['journal']['id'] = 'another',
    'mutable journal': (e) => e['journal']['immutable'] = false,
    'unposted journal': (e) => e['journal']['status'] = 'draft',
    'unbalanced lines despite balanced header': (e) =>
        e['journal']['lines'][1]['credit'] = 0,
    'wrong debit account despite balanced lines': (e) =>
        e['journal']['lines'][0]['account'] = 'another',
    'empty journal lines': (e) => e['journal']['lines'] = [],
    'unsafe amount': (e) => e['proof']['amount_minor'] = 9007199254740992,
    'negative line': (e) => e['journal']['lines'][0]['debit'] = -1,
    'missing voucher': (e) => e['voucher'] = null,
    'missing journal': (e) => e['journal'] = null,
  };
  for (final item in defects.entries) {
    test('reject ${item.key} without writes', () {
      final e = evidence();
      item.value(e);
      final before = jsonEncode(e);
      expect(() => validate(e), throwsStateError);
      expect(jsonEncode(e), before);
    });
  }
}
