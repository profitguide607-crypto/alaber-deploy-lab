import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/shipping/carrier_commission.dart';
import 'package:app/core/authorization/permission_policy.dart';

void main() {
  String read(String p) => File('lib/$p').readAsStringSync();
  test('commission uses fixed minor units plus explicitly selected basis', () {
    expect(CarrierCommission.amount(flat: 500, bps: 0, basis: 15000), 500);
    expect(CarrierCommission.amount(flat: 0, bps: 1000, basis: 15000), 1500);
    expect(CarrierCommission.amount(flat: 100, bps: 1000, basis: 500), 150);
    expect(CarrierCommission.amount(flat: 0, bps: 0, basis: 0), 0);
  });
  test(
    'rounding half-up stays exact with large native and JS-safe integers',
    () {
      expect(CarrierCommission.amount(flat: 0, bps: 5000, basis: 1), 1);
      expect(
        CarrierCommission.amount(flat: 0, bps: 10000, basis: 9007199254740991),
        9007199254740991,
      );
      expect(
        () => CarrierCommission.amount(
          flat: 1,
          bps: 10000,
          basis: 9007199254740991,
        ),
        throwsStateError,
      );
    },
  );
  test('negative or invalid percentage never produces a commission', () {
    for (final v in [-1, 10001]) {
      expect(
        () => CarrierCommission.amount(flat: 0, bps: v, basis: 100),
        throwsStateError,
      );
    }
    expect(
      () => CarrierCommission.amount(flat: -1, bps: 0, basis: 0),
      throwsStateError,
    );
    expect(
      () => CarrierCommission.amount(flat: 0, bps: 0, basis: -1),
      throwsStateError,
    );
  });
  test('new administrative routes are explicitly covered and fail closed', () {
    expect(
      PermissionPolicy.isRegisteredAdministrativeRoute(
        '/admin/delivery-partners',
      ),
      isTrue,
    );
    expect(
      PermissionPolicy.isRegisteredAdministrativeRoute(
        '/admin/marketplace/local-sources',
      ),
      isTrue,
    );
    expect(
      PermissionPolicy.route(
        null,
        '/admin/delivery-partners',
        companyId: 'any',
      ),
      isFalse,
    );
  });
  test('repository local scope guards protect saves and contract binding', () {
    final s = read('features/shipping/local_partner_service.dart');
    for (final token in [
      'runRepositoryWork',
      'selectedCompanyProvider',
      'session_user',
      'mustChangePassword',
      'partner_revision_changed',
      'local_only',
      'accounting:write',
      'companies:manage',
    ]) {
      expect(s, contains(token));
    }
    expect(s, isNot(contains('dioProvider')));
    expect(s, isNot(contains('enqueue')));
  });
  test(
    'binding captures revision and currency before shipping; no price rewrite',
    () {
      final s = read('features/shipping/carrier_commission.dart');
      for (final token in [
        'carrier_bind_before_shipping_only',
        'on_receipt_v1',
        'jsonDecode(jsonEncode(carrier))',
        'basis_minor',
        'amount_minor',
        'carrier_already_accrued',
      ]) {
        expect(s, contains(token));
      }
      expect(s, isNot(contains("'total_minor':")));
      expect(s, isNot(contains("type: 'order'")));
    },
  );
  test('receipt must exist before accrual; automatic hook is atomic', () {
    final s = read('features/orders/customer_receipt_service.dart');
    expect(
      s.indexOf("type: 'customer_receipt'"),
      lessThan(s.indexOf('CarrierCommission.accrueAtReceipt')),
    );
    expect(
      s.indexOf('return store.database.transaction'),
      lessThan(s.indexOf('CarrierCommission.accrueAtReceipt')),
    );
    final c = read('features/shipping/carrier_commission.dart');
    for (final token in [
      'carrier_receipt_required',
      'carrier_idempotency_conflict',
      'carrier_basis_changed',
      'carrier_posting_account_changed',
      'cash_paid_minor',
    ]) {
      expect(c, contains(token));
    }
    expect(c, isNot(contains('cash_drawer')));
  });
  test('carrier configuration does not write accounting transactions', () {
    final s = read('features/shipping/local_partner_service.dart');
    expect(s, isNot(contains('.post(')));
    expect(s, isNot(contains('JournalEntry(')));
    expect(s, contains("'local_partner_revision'"));
    expect(s, contains('earned_service_not_automatically_reversed'));
  });
  test(
    'navigation adds one carrier destination and keeps original bank routes',
    () {
      final s = read('features/navigation/navigation_catalog.dart');
      expect(RegExp("'/admin/delivery-partners'").allMatches(s).length, 1);
      expect(s, contains("'/admin/banks'"));
      final routes = read('features/shipping/local_partner_routes.dart');
      expect(routes, contains("kind: 'source'"));
      expect(read('app/app_routes_part.dart'), contains('...localPartnerRoutes()'));
    },
  );
}
