import 'package:app/features/account/sales_tax_draft_acknowledgement.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const body = {
    'code': 'TX',
    'nameAr': 'Display',
    'nameEn': 'Display',
    'taxType': 'sales',
    'treatment': 'standard',
    'scope': 'sales',
    'base': 'net',
    'rateBps': 125,
    'outputAccountId': 'existing',
    'sourceReference': 'Reference',
    'effectiveFrom': '2099-01-01',
    'approvalStatus': 'draft',
  };
  const row = {
    'id': 'presentation-only',
    'company_id': 'A',
    '_company': 'A',
    'code': 'TX',
    'name_ar': 'Display',
    'name_en': 'Display',
    'tax_type': 'sales',
    'treatment': 'standard',
    'scope': 'sales',
    'base': 'net',
    'rate_bps': 125,
    'output_account_id': 'existing',
    'source_reference': 'Reference',
    'effective_from': '2099-01-01',
    'effective_to': null,
    'approval_status': 'draft',
  };
  test('exact draft response is validated without creating records', () {
    SalesTaxDraftAcknowledgement.verify(row, 'A', body);
  });
  for (final field in [
    'id',
    'company_id',
    'code',
    'name_ar',
    'name_en',
    'tax_type',
    'treatment',
    'scope',
    'base',
    'rate_bps',
    'output_account_id',
    'source_reference',
    'effective_from',
    'approval_status',
  ]) {
    test('tax mismatched $field fails acknowledgement', () {
      expect(
        () => SalesTaxDraftAcknowledgement.verify(
          {...row, field: field == 'id' ? '' : 'wrong'},
          'A',
          body,
        ),
        throwsStateError,
      );
    });
  }
  test('approved response cannot count as draft save', () {
    expect(
      () => SalesTaxDraftAcknowledgement.verify(
        {...row, 'approval_status': 'approved'},
        'A',
        body,
      ),
      throwsStateError,
    );
  });
  test('foreign alias conflicts fail closed', () {
    expect(
      () => SalesTaxDraftAcknowledgement.verify(
        {...row, '_company': 'B'},
        'A',
        body,
      ),
      throwsStateError,
    );
  });
  test('null or non map acknowledgements cannot succeed', () {
    for (final value in [null, [], true]) {
      expect(
        () => SalesTaxDraftAcknowledgement.verify(value, 'A', body),
        throwsStateError,
      );
    }
  });
  test('nonrate treatment remains null instead of imposing a default', () {
    SalesTaxDraftAcknowledgement.verify(
      {...row, 'treatment': 'exempt', 'rate_bps': null},
      'A',
      {...body, 'treatment': 'exempt'}..remove('rateBps'),
    );
  });
  test('zero-rated draft explicitly acknowledges zero', () {
    SalesTaxDraftAcknowledgement.verify(
      {...row, 'treatment': 'zero_rated', 'rate_bps': 0},
      'A',
      {...body, 'treatment': 'zero_rated', 'rateBps': 0},
    );
  });
}
