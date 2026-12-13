import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// سياسة التوصيل التي تُديرها الإدارة: شرائح مسافة بأسعار ثابتة، عتبة توصيل
/// مجاني، وحدّ أقصى بعدَه تُحال المهمة إلى شركة شحن. العميل لا يكتب المبلغ.

class DeliveryTier {
  const DeliveryTier({
    required this.id,
    required this.label,
    required this.maxKm,
    required this.feeMinor,
  });

  final String id;
  final String label;
  final int maxKm;
  final int feeMinor;

  Map<String, Object?> toJson() => {
    'id': id,
    'label': label,
    'max_km': maxKm,
    'fee_minor': feeMinor,
  };

  static DeliveryTier? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString();
    final maxKm = (raw['max_km'] as num?)?.toInt();
    if (id == null || id.isEmpty || maxKm == null) return null;
    return DeliveryTier(
      id: id,
      label: raw['label']?.toString() ?? id,
      maxKm: maxKm,
      feeMinor: (raw['fee_minor'] as num?)?.toInt() ?? 0,
    );
  }
}

class DeliveryQuote {
  const DeliveryQuote({
    required this.amountMinor,
    required this.tierId,
    required this.label,
    required this.pending,
    required this.requiresCourier,
    required this.free,
  });

  final int amountMinor;
  final String tierId;
  final String label;

  /// المبلغ غير نهائي: اتفاق مع الإدارة أو إحالة إلى شركة شحن.
  final bool pending;
  final bool requiresCourier;
  final bool free;
}

class DeliveryPolicy {
  const DeliveryPolicy({
    required this.currency,
    required this.tiers,
    required this.freeAboveMinor,
    required this.courierBeyondKm,
    required this.enabled,
    required this.allowAgreement,
  });

  static const String entityType = 'delivery_policy';
  static const String defaultId = 'default';

  final String currency;
  final List<DeliveryTier> tiers;
  final int freeAboveMinor;
  final int courierBeyondKm;
  final bool enabled;
  final bool allowAgreement;

  factory DeliveryPolicy.fallback() => const DeliveryPolicy(
    currency: 'YER',
    tiers: [],
    freeAboveMinor: 0,
    courierBeyondKm: 0,
    enabled: true,
    allowAgreement: true,
  );

  DeliveryQuote quote({
    required int distanceKm,
    required int subtotalMinor,
    bool agreement = false,
  }) {
    if (!enabled) {
      return const DeliveryQuote(
        amountMinor: 0,
        tierId: 'off',
        label: 'التوصيل غير مفعّل',
        pending: false,
        requiresCourier: false,
        free: true,
      );
    }
    if (agreement && allowAgreement) {
      return const DeliveryQuote(
        amountMinor: 0,
        tierId: 'agreement',
        label: 'اتفاق مع الإدارة',
        pending: true,
        requiresCourier: false,
        free: false,
      );
    }
    if (tiers.isEmpty) {
      return const DeliveryQuote(
        amountMinor: 0,
        tierId: 'unconfigured',
        label: 'بانتظار تحديد تسعيرة التوصيل من الإدارة',
        pending: true,
        requiresCourier: false,
        free: false,
      );
    }
    if (freeAboveMinor > 0 && subtotalMinor >= freeAboveMinor) {
      return const DeliveryQuote(
        amountMinor: 0,
        tierId: 'free',
        label: 'توصيل مجاني',
        pending: false,
        requiresCourier: false,
        free: true,
      );
    }
    if (distanceKm > courierBeyondKm) {
      return DeliveryQuote(
        amountMinor: 0,
        tierId: 'courier',
        label: 'شركة شحن · تُحدَّد بعد المراجعة (حتى $courierBeyondKm كم)',
        pending: true,
        requiresCourier: true,
        free: false,
      );
    }
    final sorted = [...tiers]..sort((a, b) => a.maxKm.compareTo(b.maxKm));
    for (final tier in sorted) {
      if (distanceKm <= tier.maxKm) {
        return DeliveryQuote(
          amountMinor: tier.feeMinor,
          tierId: tier.id,
          label: tier.label,
          pending: false,
          requiresCourier: false,
          free: tier.feeMinor == 0,
        );
      }
    }
    return const DeliveryQuote(
      amountMinor: 0,
      tierId: 'courier',
      label: 'شركة شحن · تُحدَّد بعد المراجعة',
      pending: true,
      requiresCourier: true,
      free: false,
    );
  }

  Map<String, Object?> toJson() => {
    'currency': currency,
    'tiers': [for (final tier in tiers) tier.toJson()],
    'free_above_minor': freeAboveMinor,
    'courier_beyond_km': courierBeyondKm,
    'enabled': enabled,
    'allow_agreement': allowAgreement,
  };

  static DeliveryPolicy fromJson(Map<String, dynamic> raw) {
    final tiers = <DeliveryTier>[];
    final list = raw['tiers'];
    if (list is List) {
      for (final entry in list) {
        final tier = DeliveryTier.fromJson(entry);
        if (tier != null) tiers.add(tier);
      }
    }
    return DeliveryPolicy(
      currency: raw['currency']?.toString() ?? 'YER',
      tiers: tiers,
      freeAboveMinor: (raw['free_above_minor'] as num?)?.toInt() ?? 0,
      courierBeyondKm: (raw['courier_beyond_km'] as num?)?.toInt() ?? 0,
      enabled: raw['enabled'] != false,
      allowAgreement: raw['allow_agreement'] != false,
    );
  }

  DeliveryPolicy copyWith({
    String? currency,
    List<DeliveryTier>? tiers,
    int? freeAboveMinor,
    int? courierBeyondKm,
    bool? enabled,
    bool? allowAgreement,
  }) => DeliveryPolicy(
    currency: currency ?? this.currency,
    tiers: tiers ?? this.tiers,
    freeAboveMinor: freeAboveMinor ?? this.freeAboveMinor,
    courierBeyondKm: courierBeyondKm ?? this.courierBeyondKm,
    enabled: enabled ?? this.enabled,
    allowAgreement: allowAgreement ?? this.allowAgreement,
  );
}

class DeliveryPolicyStore {
  DeliveryPolicyStore(this._store);
  final LocalEntityStore _store;

  DeliveryPolicy load() {
    final row = _store.get(DeliveryPolicy.entityType, DeliveryPolicy.defaultId);
    if (row == null) {
      final fallback = DeliveryPolicy.fallback();
      return fallback;
    }
    return DeliveryPolicy.fromJson(row);
  }

  void save(DeliveryPolicy policy) {
    _store.put(
      type: DeliveryPolicy.entityType,
      id: DeliveryPolicy.defaultId,
      payload: policy.toJson(),
    );
  }
}

final deliveryPolicyProvider = FutureProvider<DeliveryPolicy>((ref) async {
  final database = await ref.read(localDatabaseProvider.future);
  return DeliveryPolicyStore(LocalEntityStore(database)).load();
});
