import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/shipping/shipping.dart';

void main() {
  final DateTime t0 = DateTime.utc(2026, 10, 27, 9);

  group('DeliveryMethod.quote', () {
    test('flat fee ignores basket value', () {
      const DeliveryMethod m = DeliveryMethod(id: 'm', name: 'ثابت', feeMinor: 1500);
      expect(m.quote(subtotalMinor: 100), 1500);
      expect(m.quote(subtotalMinor: 900000), 1500);
    });

    test('free over threshold zeroes the fee', () {
      const DeliveryMethod m = DeliveryMethod(
          id: 'm', name: 'مجاني', kind: DeliveryKind.freeOver, feeMinor: 2000, freeOverMinor: 30000);
      expect(m.quote(subtotalMinor: 29999), 2000);
      expect(m.quote(subtotalMinor: 30000), 0);
    });

    test('weight pricing rounds up to the next kg', () {
      const DeliveryMethod m = DeliveryMethod(
          id: 'm', name: 'وزن', kind: DeliveryKind.weight, feeMinor: 500, perKgMinor: 300);
      expect(m.quote(subtotalMinor: 1000, weightG: 1), 800);
      expect(m.quote(subtotalMinor: 1000, weightG: 1000), 800);
      expect(m.quote(subtotalMinor: 1000, weightG: 1001), 1100);
      expect(m.quote(subtotalMinor: 1000, weightG: 3500), 1700);
    });

    test('weight cap and COD support can disqualify a method', () {
      const DeliveryMethod m = DeliveryMethod(
          id: 'm', name: 'محدود', maxWeightG: 5000, codSupported: false);
      expect(m.quote(subtotalMinor: 100, weightG: 6000), isNull);
      expect(m.quote(subtotalMinor: 100, cashOnDelivery: true), isNull);
      expect(m.quote(subtotalMinor: 100, weightG: 4000), 0);
    });

    test('inactive methods never quote', () {
      const DeliveryMethod m = DeliveryMethod(id: 'm', name: 'ملغى', active: false);
      expect(m.quote(subtotalMinor: 100), isNull);
    });

    test('pickup is always free', () {
      const DeliveryMethod m =
          DeliveryMethod(id: 'm', name: 'استلام', kind: DeliveryKind.pickup, feeMinor: 9999);
      expect(m.quote(subtotalMinor: 0), 0);
    });

    test('cheapest picks the lowest fee and nulls when nothing serves', () {
      const List<DeliveryMethod> methods = <DeliveryMethod>[
        DeliveryMethod(id: 'a', name: 'سريع', feeMinor: 3000),
        DeliveryMethod(id: 'b', name: 'اقتصادي', feeMinor: 1200),
        DeliveryMethod(id: 'c', name: 'ملغى', feeMinor: 0, active: false),
      ];
      expect(DeliveryMethod.cheapest(methods, subtotalMinor: 100)!.id, 'b');
      expect(DeliveryMethod.cheapest(const <DeliveryMethod>[], subtotalMinor: 1), isNull);
    });

    test('eta label and zone coverage', () {
      expect(const DeliveryMethod(id: 'm', name: 'x', minDays: 1, maxDays: 1).etaLabel, '1 يوم');
      expect(const DeliveryMethod(id: 'm', name: 'x', minDays: 2, maxDays: 4).etaLabel, '2–4 أيام');
      expect(const DeliveryZone(id: 'z', name: 'الرياض', city: 'الرياض').covers(city: 'الرياض'), isTrue);
      expect(const DeliveryZone(id: 'z', name: 'الرياض', city: 'الرياض').covers(city: 'جدة'), isFalse);
      expect(const DeliveryZone(id: 'z', name: 'x', postalPrefix: '12').covers(postalCode: '12345'), isTrue);
      expect(const DeliveryZone(id: 'z', name: 'x', postalPrefix: '12').covers(postalCode: '99'), isFalse);
      expect(const DeliveryZone(id: 'z', name: 'x', active: false).covers(), isFalse);
    });
  });

  group('Shipment state machine', () {
    Shipment fresh() => Shipment(id: 'sh1', orderId: 'o1', methodId: 'm1', feeMinor: 1500);

    test('happy path to delivered with a full timeline', () {
      final Shipment s = fresh()..trackingNo = 'TRK-9';
      expect(s.advance(ShipmentStatus.labelIssued, at: t0), isTrue);
      expect(s.advance(ShipmentStatus.pickedUp, at: t0.add(const Duration(hours: 1))), isTrue);
      expect(s.advance(ShipmentStatus.inTransit, at: t0.add(const Duration(hours: 5))), isTrue);
      expect(s.advance(ShipmentStatus.outForDelivery, at: t0.add(const Duration(hours: 9))), isTrue);
      expect(s.advance(ShipmentStatus.delivered, at: t0.add(const Duration(hours: 11))), isTrue);
      expect(s.status, ShipmentStatus.delivered);
      expect(s.isTerminal, isTrue);
      expect(s.timeline.map((ShipmentEvent e) => e.status).toList(), <ShipmentStatus>[
        ShipmentStatus.labelIssued,
        ShipmentStatus.pickedUp,
        ShipmentStatus.inTransit,
        ShipmentStatus.outForDelivery,
        ShipmentStatus.delivered,
      ]);
    });

    test('illegal jumps are refused without mutating state', () {
      final Shipment s = fresh();
      expect(s.advance(ShipmentStatus.delivered), isFalse);
      expect(s.status, ShipmentStatus.created);
      expect(s.events, isEmpty);
      expect(Shipment.canTransition(ShipmentStatus.created, ShipmentStatus.inTransit), isFalse);
    });

    test('label cannot be issued without a tracking number', () {
      final Shipment s = fresh();
      expect(s.advance(ShipmentStatus.labelIssued), isFalse);
      expect(s.status, ShipmentStatus.created);
      s.trackingNo = 'TRK';
      expect(s.advance(ShipmentStatus.labelIssued), isTrue);
    });

    test('failed shipment can retry or return, terminal states are frozen', () {
      final Shipment s = fresh()..trackingNo = 'T';
      s.advance(ShipmentStatus.labelIssued);
      s.advance(ShipmentStatus.pickedUp);
      expect(s.advance(ShipmentStatus.failed), isTrue);
      expect(s.advance(ShipmentStatus.inTransit), isTrue);
      expect(s.advance(ShipmentStatus.outForDelivery), isTrue);
      expect(s.advance(ShipmentStatus.delivered), isTrue);
      expect(s.advance(ShipmentStatus.cancelled), isFalse);
    });

    test('wire status mapping accepts snake case and unknown defaults to created', () {
      expect(shipmentStatusFromWire('out_for_delivery'), ShipmentStatus.outForDelivery);
      expect(shipmentStatusFromWire('inTransit'), ShipmentStatus.inTransit);
      expect(shipmentStatusFromWire('who-knows'), ShipmentStatus.created);
    });
  });
}
