import 'package:app/features/reports/cost_center_result.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const body = {
    'code': 'CC',
    'nameAr': 'Display',
    'nameEn': 'Display',
    'centerType': 'branch',
    'parentId': 'p',
  };
  const row = {
    'id': 'presentation-only',
    'company_id': 'A',
    'code': 'CC',
    'name_ar': 'Display',
    'name_en': 'Display',
    'center_type': 'branch',
    'parent_id': 'p',
    'is_active': 1,
  };
  test('exact server center acknowledgement passes pure validation', () {
    CostCenterAcknowledgement.create(row, 'A', body);
  });
  for (final field in row.keys) {
    test('missing center $field is not acknowledged', () {
      final changed = Map<String, dynamic>.from(row)..remove(field);
      expect(
        () => CostCenterAcknowledgement.create(changed, 'A', body),
        throwsA(isA<CostCenterUncertain>()),
      );
    });
    test('mismatched center $field is not acknowledged', () {
      final changed = {...row, field: field == 'id' ? '' : 'unexpected'};
      expect(
        () => CostCenterAcknowledgement.create(changed, 'A', body),
        throwsA(isA<CostCenterUncertain>()),
      );
    });
  }
  test('conflicting ownership aliases are rejected', () {
    expect(
      () => CostCenterAcknowledgement.create(
        {...row, 'companyId': 'B'},
        'A',
        body,
      ),
      throwsA(isA<CostCenterUncertain>()),
    );
  });
  test('null/list response is never an acknowledgement', () {
    for (final data in [null, [], 'ok']) {
      expect(
        () => CostCenterAcknowledgement.create(data, 'A', body),
        throwsA(isA<CostCenterUncertain>()),
      );
    }
  });
  for (final center in ['center', null]) {
    test(
      'assignment and unassignment require explicit exact fields $center',
      () {
        final data = {
          'companyId': 'A',
          'warehouseId': 'w',
          'costCenterId': center,
        };
        CostCenterAcknowledgement.assignment(data, 'A', 'w', center);
        expect(
          () => CostCenterAcknowledgement.assignment(
            {...data, 'companyId': 'B'},
            'A',
            'w',
            center,
          ),
          throwsA(isA<CostCenterUncertain>()),
        );
        expect(
          () => CostCenterAcknowledgement.assignment(
            {'companyId': 'A', 'warehouseId': 'w'},
            'A',
            'w',
            center,
          ),
          throwsA(isA<CostCenterUncertain>()),
        );
      },
    );
  }
  for (final revoke in [true, false]) {
    test(
      'access response checks user company center and transition $revoke',
      () {
        final data = {
          'companyId': 'A',
          'userId': 'u',
          'costCenterId': 'c',
          'status': revoke ? 'revoked' : 'granted',
        };
        CostCenterAcknowledgement.access(data, 'A', 'c', 'u', revoke);
        for (final field in data.keys) {
          expect(
            () => CostCenterAcknowledgement.access(
              {...data, field: field == 'id' ? '' : 'wrong'},
              'A',
              'c',
              'u',
              revoke,
            ),
            throwsA(isA<CostCenterUncertain>()),
          );
        }
      },
    );
  }
  test('uncertain exception contains no endpoint payload or secrets', () {
    expect(
      const CostCenterUncertain().toString(),
      'cost_center_original_result_requires_review',
    );
  });
}
