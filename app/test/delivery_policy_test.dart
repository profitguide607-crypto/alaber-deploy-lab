import 'package:app/features/cart/delivery_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Explicit test configuration, not a runtime default. Not executed in this round.
  final policy = DeliveryPolicy(
    currency: 'YER',
    tiers: const [
      DeliveryTier(id: 'a', label: 'Category 1', maxKm: 5, feeMinor: 500),
      DeliveryTier(id: 'b', label: 'Category 2', maxKm: 10, feeMinor: 1000),
      DeliveryTier(id: 'c', label: 'Category 3', maxKm: 20, feeMinor: 2000),
      DeliveryTier(id: 'd', label: 'Category 4', maxKm: 50, feeMinor: 3000),
    ],
    freeAboveMinor: 100000,
    courierBeyondKm: 50,
    enabled: true,
    allowAgreement: true,
  );

  test('each distance band resolves to its own fixed fee', () {
    expect(policy.quote(distanceKm: 3, subtotalMinor: 15000).amountMinor, 500);
    expect(policy.quote(distanceKm: 8, subtotalMinor: 15000).amountMinor, 1000);
    expect(
      policy.quote(distanceKm: 15, subtotalMinor: 15000).amountMinor,
      2000,
    );
    expect(
      policy.quote(distanceKm: 30, subtotalMinor: 15000).amountMinor,
      3000,
    );
  });

  test('beyond the last band the task is handed to a courier and no fee is invented', () {
    final quote = policy.quote(distanceKm: 70, subtotalMinor: 15000);
    expect(quote.requiresCourier, isTrue);
    expect(quote.pending, isTrue);
    expect(quote.amountMinor, 0);
  });

  test('a large basket above the threshold ships free', () {
    final quote = policy.quote(distanceKm: 15, subtotalMinor: 150000);
    expect(quote.free, isTrue);
    expect(quote.amountMinor, 0);
  });

  test('agreement with the administration keeps the fee open for approval', () {
    final quote = policy.quote(
      distanceKm: 8,
      subtotalMinor: 15000,
      agreement: true,
    );
    expect(quote.tierId, 'agreement');
    expect(quote.pending, isTrue);
    expect(quote.amountMinor, 0);
  });

  test('a disabled policy charges nothing', () {
    final off = policy.copyWith(enabled: false);
    expect(off.quote(distanceKm: 8, subtotalMinor: 15000).amountMinor, 0);
  });

  test('policy survives a json roundtrip with admin edits intact', () {
    final edited = policy.copyWith(
      tiers: const [
        DeliveryTier(
          id: 'city',
          label: 'داخل المدينة',
          maxKm: 12,
          feeMinor: 750,
        ),
      ],
      freeAboveMinor: 200000,
      courierBeyondKm: 40,
    );
    final restored = DeliveryPolicy.fromJson(
      Map<String, dynamic>.from(edited.toJson()),
    );
    expect(restored.tiers.single.feeMinor, 750);
    expect(restored.freeAboveMinor, 200000);
    expect(restored.courierBeyondKm, 40);
    expect(
      restored.quote(distanceKm: 10, subtotalMinor: 1000).amountMinor,
      750,
    );
  });
}
