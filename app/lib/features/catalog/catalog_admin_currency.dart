import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'catalog_repository.dart';

int? catalogMinorUnitFor(WidgetRef ref, String companyId) {
  final currency = ref
      .read(companiesProvider)
      .asData
      ?.value
      .where((item) => item.id == companyId)
      .firstOrNull
      ?.currency;
  return ref
          .read(currenciesProvider)
          .asData
          ?.value
          .where((unit) => unit.code == currency)
          .firstOrNull
          ?.minorUnit;
}
