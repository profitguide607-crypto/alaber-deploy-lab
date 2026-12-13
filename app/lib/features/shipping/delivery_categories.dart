import '../../core/formatting/financial_numbers.dart';
import 'delivery_service_area.dart';
import '../../core/database/local_entity_store.dart';

/// Shipping management owns category names, currencies and fees. No seed prices.
class DeliveryCategory {
  const DeliveryCategory({
    required this.id,
    required this.nameAr,
    required this.feeMinor,
    required this.currency,
    this.active = true,
    this.revision = 0,
    this.serviceVariantId,
    this.revenueAccountId,
    this.serviceAreaPolicy = 'all',
    this.serviceAreas = const [],
  });

  final String id;
  final String nameAr;
  final int feeMinor;
  final String currency;
  final bool active;
  final String serviceAreaPolicy;
  final List<String> serviceAreas;
  final int revision;
  final String? serviceVariantId, revenueAccountId;

  Map<String, dynamic> toRow(String company) => <String, dynamic>{
    'id': id,
    'company_id': company,
    '_company': company,
    'name_ar': nameAr,
    'fee_minor': feeMinor,
    'currency': currency,
    'is_active': active ? 1 : 0,
    'source': 'delivery_category',
    'revision': revision,
    'service_area_policy': serviceAreaPolicy,
    'service_areas': DeliveryServiceArea.validate(
      serviceAreaPolicy,
      serviceAreas,
    ),
  };

  static DeliveryCategory fromRow(Map<String, dynamic> row) => DeliveryCategory(
    id: '${row['id']}',
    nameAr: '${row['name_ar'] ?? row['name'] ?? ''}',
    feeMinor: (row['fee_minor'] as num?)?.toInt() ?? 0,
    currency: '${row['currency'] ?? 'YER'}',
    revision: (row['revision'] as num?)?.toInt() ?? 0,
    serviceVariantId: row['service_variant_id']?.toString(),
    revenueAccountId: row['revenue_account_id']?.toString(),
    active: row['is_active'] == 1 || row['is_active'] == true,
    serviceAreaPolicy: row['service_area_policy'] as String? ?? 'all',
    serviceAreas: DeliveryServiceArea.validate(
      row['service_area_policy'] as String? ?? 'all',
      ((row['service_areas'] as List?) ?? []).cast<String>(),
    ),
  );

  String get label => '$nameAr · ${formatFee()}';

  String formatFee() {
    final digits = currency == 'YER'
        ? 0
        : currency == 'JOD' || currency == 'KWD'
        ? 3
        : 2;
    return '${FinancialNumbers.formatMinor(feeMinor, digits)} $currency';
  }
}

/// تخزين محلي بسيط فوق LocalEntityStore. لا نموذج موازٍ للمخزن.
abstract final class DeliveryCategories {
  static const String docType = 'delivery_category';

  /// Only registered, active currencies with a usable minor-unit definition.
  static Map<String, int> activeCurrencyUnits(LocalEntityStore store) {
    final units = <String, int>{};
    final ambiguous = <String>{};
    for (final row in store.list('currency')) {
      final code = row['code'] ?? row['id'];
      final minor = row['minor_unit'];
      if (code is! String ||
          !RegExp(r'^[A-Z]{3}$').hasMatch(code) ||
          minor is! int ||
          minor < 0 ||
          minor > 4 ||
          row['is_active'] == false ||
          row['is_active'] == 0) {
        continue;
      }
      if (units.containsKey(code) && units[code] != minor) ambiguous.add(code);
      units[code] = minor;
    }
    for (final code in ambiguous) {
      units.remove(code);
    }
    return units;
  }

  static String? editorCurrency(
    LocalEntityStore store,
    String company,
    Map<String, int> units, {
    DeliveryCategory? existing,
  }) {
    final row = store.get('company', company);
    final preferred =
        existing?.currency ?? row?['functional_currency'] ?? row?['currency'];
    return preferred is String && units.containsKey(preferred)
        ? preferred
        : null;
  }

  static bool _belongsTo(Map<String, dynamic> row, String company) {
    final scopes = [
      row['_company'],
      row['company_id'],
      row['companyId'],
    ].where((value) => value != null && value != '');
    return company.isNotEmpty &&
        scopes.isNotEmpty &&
        scopes.every((value) => value == company);
  }

  static List<DeliveryCategory> list(
    LocalEntityStore store,
    String company, {
    bool onlyActive = false,
  }) {
    final rows = store
        .list(docType)
        .where((row) => _belongsTo(row, company))
        .map(DeliveryCategory.fromRow)
        .where((c) => onlyActive ? c.active : true)
        .toList();
    rows.sort((a, b) => a.feeMinor.compareTo(b.feeMinor));
    return rows;
  }

  static DeliveryCategory upsert(
    LocalEntityStore store,
    String company, {
    String? id,
    required String nameAr,
    required int feeMinor,
    required String currency,
    bool active = true,
    String? serviceAreaPolicy,
    List<String>? serviceAreas,
  }) {
    final name = nameAr.trim();
    if (name.isEmpty) throw StateError('delivery_category_name_required');
    if (feeMinor < 0 || feeMinor > 9007199254740991) {
      throw StateError('delivery_category_fee_invalid');
    }
    final rowId =
        id ?? '$company:dc-${DateTime.now().toUtc().microsecondsSinceEpoch}';
    final old = store.get(docType, rowId);
    if (old != null && !_belongsTo(old, company)) {
      throw StateError('delivery_category_company_mismatch');
    }
    if (!RegExp(r'^[A-Z]{3}$').hasMatch(currency)) {
      throw StateError('currency_required');
    }
    if (!store
        .list('currency')
        .any(
          (r) =>
              (r['code'] ?? r['id']) == currency &&
              r['is_active'] != 0 &&
              r['is_active'] != false,
        )) {
      throw StateError('currency_not_registered');
    }
    final areaPolicy =
        serviceAreaPolicy ?? old?['service_area_policy'] as String? ?? 'all';
    final areas = DeliveryServiceArea.validate(
      areaPolicy,
      serviceAreas ?? ((old?['service_areas'] as List?) ?? []).cast<String>(),
    );
    final category = DeliveryCategory(
      id: rowId,
      nameAr: name,
      feeMinor: feeMinor,
      currency: currency,
      active: active,
      revision: ((old?['revision'] as int?) ?? 0) + 1,
      serviceAreaPolicy: areaPolicy,
      serviceAreas: areas,
    );
    store.put(type: docType, id: rowId, payload: category.toRow(company));
    return category;
  }

  static void archive(LocalEntityStore store, String company, String id) {
    final row = store.get(docType, id);
    if (row == null) throw StateError('delivery_category_not_found');
    if (!_belongsTo(row, company)) {
      throw StateError('delivery_category_company_mismatch');
    }
    store.put(
      type: docType,
      id: id,
      payload: <String, dynamic>{...row, 'is_active': 0},
    );
  }
}
