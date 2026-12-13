import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/orders/customer_return_policy.dart';
import 'package:app/features/orders/customer_return_review.dart';

void main() {
  test('new receipt freezes the independent intake deadline at 24h', () {
    final start = DateTime.utc(2026, 11, 10, 12),
        p = customerReturnSnapshot(DateTime.utc(2026, 11, 10, 12));
    expect(customerReturnWindowHours, 24);
    expect(p['version'], 'customer-intake-v1');
    expect(
      customerReturnWindow(p, start.add(const Duration(hours: 24))).allowed,
      true,
    );
    expect(
      customerReturnWindow(
        p,
        start.add(const Duration(hours: 24, microseconds: 1)),
      ).allowed,
      false,
    );
    expect(
      customerReturnWindow(
        p,
        start.subtract(const Duration(seconds: 1)),
      ).allowed,
      false,
    );
  });
  test('legacy receipts require manual policy review without retrospective rejection', () {
    final result = customerReturnWindow(null, DateTime.utc(2026, 11, 10));
    expect(result.allowed, true);
    expect(result.manualReview, true);
  });
  test('corrupt policy snapshots fail closed', () {
    expect(
      customerReturnWindow({
        'version': customerReturnPolicyVersion,
        'received_at': 'bad',
        'deadline_at': 'bad',
      }, DateTime.utc(2026, 11, 10)).allowed,
      false,
    );
  });
  test('customer labels distinguish review, rejection and fulfilled authoritative return', () {
    expect(returnRequestStateLabel('reviewing'), contains('تحت المراجعة'));
    expect(returnRequestStateLabel('rejected'), contains('مرفوض'));
    expect(returnRequestStateLabel('fulfilled'), contains('مستند مرتجع معتمد'));
  });
}
