/// Read-only projection guard. A rate without an explicit, unambiguous base
/// must not be relabelled when the company's functional currency changes.
/// Historical rows are retained untouched for authorized review.
abstract final class CurrencyRateScope {
  static bool matches(
    Map<String, dynamic> row, {
    required String company,
    required String? functionalCurrency,
  }) {
    if (company.isEmpty || functionalCurrency == null) return false;
    final owners = [
      row['_company'],
      row['company_id'],
      row['companyId'],
    ].where((v) => v != null).map((v) => v.toString()).toList();
    final bases = [
      row['base_currency'],
      row['baseCurrency'],
      row['functional_currency'],
      row['functionalCurrency'],
    ].where((v) => v != null).map((v) => v.toString()).toList();
    return owners.isNotEmpty &&
        owners.every((v) => v == company) &&
        bases.isNotEmpty &&
        bases.every((v) => v == functionalCurrency);
  }
}
