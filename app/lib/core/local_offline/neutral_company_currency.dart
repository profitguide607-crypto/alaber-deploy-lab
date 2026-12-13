import '../../features/account/currency_settings_models.dart';
import '../database/local_entity_store.dart';

/// Pure metadata decision. No amount, exchange rate or balance is manufactured.
Map<String, dynamic>? newCompanyCurrencyDefinition({
  required String code,
  required Map<String, dynamic>? existing,
  required bool deleted,
  required bool pending,
}) {
  if (!RegExp(r'^[A-Z]{3}$').hasMatch(code) || deleted || pending) {
    throw StateError('company_currency_registration_requires_review');
  }
  if (existing != null) {
    final digits = existing['minor_unit'];
    if (existing['code'] != code ||
        digits is! int ||
        digits < 0 ||
        digits > 4 ||
        existing['is_active'] == false ||
        existing['is_active'] == 0) {
      throw StateError('company_currency_registration_requires_review');
    }
    return null; // Preserve a registered/historically used precision verbatim.
  }
  final definition = supportedCurrency(code);
  if (definition == null) {
    throw StateError('company_currency_registration_requires_review');
  }
  return {
    'code': code,
    'minor_unit': definition.minorUnit,
    'name_ar': definition.nameAr,
    'name_en': definition.nameEn,
    'source': 'explicit_new_company_setup',
  };
}

/// Called only inside the existing owner-authorized new-company transaction.
void registerNewCompanyCurrency(LocalEntityStore store, String code) {
  final raw = store.database.entityRecord('currency', code);
  final row = newCompanyCurrencyDefinition(
    code: code,
    existing: store.get('currency', code),
    deleted: raw?['deleted'] == 1,
    pending: store.database.hasOutstandingSyncOperation('currency', code),
  );
  if (row == null) return;
  store.put(type: 'currency', id: code, payload: row);
  if (store.get('currency', code)?['minor_unit'] != row['minor_unit']) {
    throw StateError('company_currency_registration_not_persisted');
  }
}
