/// Delivery + shipment domain (pure Dart). Mirrors server migration 061.
library;

enum DeliveryKind { flat, weight, freeOver, pickup }

const Map<DeliveryKind, String> deliveryKindLabelAr = <DeliveryKind, String>{
  DeliveryKind.flat: 'سعر ثابت',
  DeliveryKind.weight: 'حسب الوزن',
  DeliveryKind.freeOver: 'مجاني بعد حد معين',
  DeliveryKind.pickup: 'استلام من الفرع',
};

enum ShipmentStatus {
  created,
  labelIssued,
  pickedUp,
  inTransit,
  outForDelivery,
  delivered,
  failed,
  returned,
  cancelled,
}

const Map<ShipmentStatus, String> shipmentStatusLabelAr =
    <ShipmentStatus, String>{
      ShipmentStatus.created: 'تم الإنشاء',
      ShipmentStatus.labelIssued: 'صدرت بوليصة الشحن',
      ShipmentStatus.pickedUp: 'تم الاستلام من المتجر',
      ShipmentStatus.inTransit: 'في الطريق',
      ShipmentStatus.outForDelivery: 'قيد التوصيل',
      ShipmentStatus.delivered: 'تم التسليم',
      ShipmentStatus.failed: 'تعذر التسليم',
      ShipmentStatus.returned: 'مرتجع',
      ShipmentStatus.cancelled: 'ملغى',
    };

ShipmentStatus shipmentStatusFromWire(String value) {
  final String v = value.trim().toLowerCase();
  for (final ShipmentStatus s in ShipmentStatus.values) {
    if (s.name.toLowerCase() == v || _snake(s.name) == v) return s;
  }
  return ShipmentStatus.created;
}

String _snake(String input) {
  final StringBuffer out = StringBuffer();
  for (int i = 0; i < input.length; i++) {
    final String ch = input[i];
    final bool upper = ch.toUpperCase() == ch && ch.toLowerCase() != ch;
    if (upper && i > 0) out.write('_');
    out.write(ch.toLowerCase());
  }
  return out.toString();
}

class DeliveryZone {
  const DeliveryZone({
    required this.id,
    required this.name,
    this.city = '',
    this.postalPrefix = '',
    this.active = true,
  });
  final String id;
  final String name;
  final String city;
  final String postalPrefix;
  final bool active;

  bool covers({String? city, String? postalCode}) {
    if (!active) return false;
    if (this.city.isNotEmpty && city != null && city.trim().isNotEmpty) {
      if (this.city.trim() != city.trim()) return false;
    }
    if (postalPrefix.isNotEmpty &&
        postalCode != null &&
        postalCode.trim().isNotEmpty) {
      if (!postalCode.trim().startsWith(postalPrefix)) return false;
    }
    return true;
  }
}

class DeliveryMethod {
  const DeliveryMethod({
    required this.id,
    required this.name,
    this.carrier = '',
    this.kind = DeliveryKind.flat,
    this.feeMinor = 0,
    this.perKgMinor = 0,
    this.freeOverMinor,
    this.minDays = 1,
    this.maxDays = 2,
    this.maxWeightG,
    this.codSupported = true,
    this.zoneId,
    this.active = true,
  });

  final String id;
  final String name;
  final String carrier;
  final DeliveryKind kind;
  final int feeMinor;
  final int perKgMinor;
  final int? freeOverMinor;
  final int minDays;
  final int maxDays;
  final int? maxWeightG;
  final bool codSupported;
  final String? zoneId;
  final bool active;

  String get etaLabel =>
      minDays == maxDays ? '$minDays يوم' : '$minDays–$maxDays أيام';

  /// null = method cannot serve this basket (weight cap / inactive).
  int? quote({
    required int subtotalMinor,
    int weightG = 0,
    bool cashOnDelivery = false,
  }) {
    if (!active) return null;
    if (maxWeightG != null && weightG > maxWeightG!) return null;
    if (cashOnDelivery && !codSupported) return null;
    switch (kind) {
      case DeliveryKind.pickup:
        return 0;
      case DeliveryKind.freeOver:
        final int? threshold = freeOverMinor;
        if (threshold != null && subtotalMinor >= threshold) return 0;
        return feeMinor;
      case DeliveryKind.weight:
        final int kg = weightG <= 0 ? 1 : ((weightG + 999) ~/ 1000);
        return feeMinor + kg * perKgMinor;
      case DeliveryKind.flat:
        return feeMinor;
    }
  }

  /// Best (cheapest) method for the basket, or null when none can serve it.
  static DeliveryMethod? cheapest(
    List<DeliveryMethod> methods, {
    required int subtotalMinor,
    int weightG = 0,
    bool cashOnDelivery = false,
  }) {
    DeliveryMethod? best;
    int bestFee = 1 << 30;
    for (final DeliveryMethod m in methods) {
      final int? fee = m.quote(
        subtotalMinor: subtotalMinor,
        weightG: weightG,
        cashOnDelivery: cashOnDelivery,
      );
      if (fee == null) continue;
      if (fee < bestFee) {
        bestFee = fee;
        best = m;
      }
    }
    return best;
  }
}

class Shipment {
  Shipment({
    required this.id,
    required this.orderId,
    required this.methodId,
    this.status = ShipmentStatus.created,
    this.carrier = '',
    this.trackingNo = '',
    this.recipientName = '',
    this.recipientPhone = '',
    this.feeMinor = 0,
    this.codMinor = 0,
    List<ShipmentEvent> events = const <ShipmentEvent>[],
  }) : events = List<ShipmentEvent>.from(events);

  final String id;
  final String orderId;
  final String methodId;
  ShipmentStatus status;
  String carrier;
  String trackingNo;
  String recipientName;
  String recipientPhone;
  int feeMinor;
  int codMinor;
  final List<ShipmentEvent> events;

  static const Map<ShipmentStatus, List<ShipmentStatus>> _next =
      <ShipmentStatus, List<ShipmentStatus>>{
        ShipmentStatus.created: <ShipmentStatus>[
          ShipmentStatus.labelIssued,
          ShipmentStatus.cancelled,
        ],
        ShipmentStatus.labelIssued: <ShipmentStatus>[
          ShipmentStatus.pickedUp,
          ShipmentStatus.cancelled,
        ],
        ShipmentStatus.pickedUp: <ShipmentStatus>[
          ShipmentStatus.inTransit,
          ShipmentStatus.failed,
        ],
        ShipmentStatus.inTransit: <ShipmentStatus>[
          ShipmentStatus.outForDelivery,
          ShipmentStatus.failed,
        ],
        ShipmentStatus.outForDelivery: <ShipmentStatus>[
          ShipmentStatus.delivered,
          ShipmentStatus.failed,
        ],
        ShipmentStatus.failed: <ShipmentStatus>[
          ShipmentStatus.returned,
          ShipmentStatus.inTransit,
        ],
        ShipmentStatus.delivered: <ShipmentStatus>[],
        ShipmentStatus.returned: <ShipmentStatus>[],
        ShipmentStatus.cancelled: <ShipmentStatus>[],
      };

  static bool canTransition(ShipmentStatus from, ShipmentStatus to) =>
      (_next[from] ?? const <ShipmentStatus>[]).contains(to);

  bool advance(
    ShipmentStatus to, {
    DateTime? at,
    String note = '',
    String actor = 'admin',
  }) {
    if (!canTransition(status, to)) return false;
    if (to == ShipmentStatus.labelIssued && trackingNo.trim().isEmpty) {
      return false;
    }
    status = to;
    events.add(
      ShipmentEvent(
        status: to,
        at: at ?? DateTime.now().toUtc(),
        note: note,
        actor: actor,
      ),
    );
    return true;
  }

  bool get isTerminal =>
      status == ShipmentStatus.delivered ||
      status == ShipmentStatus.returned ||
      status == ShipmentStatus.cancelled;

  /// Customer-facing tracking timeline (newest last), Amazon-like.
  List<ShipmentEvent> get timeline =>
      List<ShipmentEvent>.from(events)
        ..sort((ShipmentEvent a, ShipmentEvent b) => a.at.compareTo(b.at));
}

class ShipmentEvent {
  const ShipmentEvent({
    required this.status,
    required this.at,
    this.note = '',
    this.actor = 'system',
  });
  final ShipmentStatus status;
  final DateTime at;
  final String note;
  final String actor;
}
