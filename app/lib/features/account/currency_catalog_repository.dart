import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/database/repository_write_scope.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../auth/auth_repository.dart';
import '../catalog/catalog_repository.dart';
import 'currency_settings_models.dart';

/// Uses the existing currency entity and server catalog; no second registry.
class CurrencyCatalogRepository {
  CurrencyCatalogRepository(this.ref);
  final Ref ref;

  bool get canManage {
    final db = ref.read(localDatabaseProvider).asData?.value;
    final user = ref.read(sessionProvider).asData?.value;
    if (db == null ||
        user == null ||
        !user.isActive ||
        user.isGuest ||
        user.mustChangePassword ||
        ref.read(selectedCompanyProvider) == null) {
      return false;
    }
    final store = LocalEntityStore(db);
    final saved = user.isLocalOnly ? store.get('session_user', user.id) : null;
    if (user.isLocalOnly && saved == null) return false;
    final actor = saved == null ? user : SessionUser.fromJson(saved);
    if (actor.id != user.id ||
        !actor.isActive ||
        actor.isGuest ||
        actor.mustChangePassword) {
      return false;
    }
    final companies = store
        .list('company')
        .where((row) => row['is_active'] != false && row['is_active'] != 0)
        .toList();
    return companies.isNotEmpty &&
        companies.every(
          (row) => actor.hasPermissionFor('${row['id']}', 'users:manage'),
        );
  }

  bool isRegistered(String code) {
    final db = ref.read(localDatabaseProvider).asData?.value;
    final row = db == null ? null : LocalEntityStore(db).get('currency', code);
    return row != null && registeredCurrency(row) != null;
  }

  Future<List<SupportedCurrency>> list() => runRepositoryWork(ref, () async {
    await ref.read(catalogRepositoryProvider).currencies();
    final db = await ref.read(localDatabaseProvider.future);
    return catalogDefinitions(LocalEntityStore(db).list('currency'));
  });

  Future<void> save({
    required String code,
    required String nameAr,
    required String nameEn,
    required int minorUnit,
    required bool editing,
  }) {
    final input = validateCurrencyDefinition(
      code: code,
      nameAr: nameAr,
      nameEn: nameEn,
      minorUnit: minorUnit,
    );
    final actor = ref.read(sessionProvider).asData?.value;
    return runRepositoryWork(ref, () async {
      final db = await ref.read(localDatabaseProvider.future);
      final store = LocalEntityStore(db);
      final old = store.get('currency', input.code);
      final raw = db.entityRecord('currency', input.code);
      if (raw?['deleted'] == 1 ||
          db.hasOutstandingSyncOperation('currency', input.code)) {
        throw StateError('currency_definition_requires_review');
      }
      if (editing && old == null) throw StateError('currency_not_registered');
      if (!editing && old != null) {
        throw StateError('currency_code_already_exists');
      }
      if (editing && old!['minor_unit'] != input.minorUnit) {
        throw StateError('currency_precision_immutable');
      }
      if (old?['is_active'] == false || old?['is_active'] == 0) {
        throw StateError('currency_definition_requires_review');
      }
      final payload = <String, dynamic>{
        'code': input.code,
        'nameAr': input.nameAr,
        'nameEn': input.nameEn,
        if (!editing) 'minorUnit': input.minorUnit,
      };
      final localOnly = actor!.isLocalOnly;
      Map<String, dynamic>? confirmed;
      if (!localOnly) {
        if (!ref.read(networkSettingsProvider).allowsNetwork) {
          throw StateError('currency_catalog_server_confirmation_required');
        }
        final dio = ref.read(dioProvider);
        final response = editing
            ? await dio.patch<Map<String, dynamic>>(
                '/currencies/${input.code}',
                data: payload,
              )
            : await dio.post<Map<String, dynamic>>(
                '/currencies',
                data: payload,
              );
        confirmed = response.data;
        final verified = confirmed == null
            ? null
            : registeredCurrency(confirmed);
        if (verified == null ||
            verified.code != input.code ||
            verified.minorUnit != input.minorUnit ||
            verified.nameAr != input.nameAr ||
            verified.nameEn != input.nameEn) {
          throw StateError('currency_catalog_confirmation_invalid');
        }
      }
      // runRepositoryWork fences the entire remote wait; recheck live authority
      // before the synchronous transaction, not just before opening the dialog.
      if (!canManage ||
          !identical(ref.read(sessionProvider).asData?.value, actor)) {
        throw LocalWriteBlocked('currency_catalog_context_changed');
      }
      db.transaction(() {
        final live = store.get('currency', input.code);
        if (editing &&
            (live == null || live['minor_unit'] != input.minorUnit)) {
          throw StateError('currency_catalog_context_changed');
        }
        if (!editing && store.get('currency', input.code) != null) {
          throw StateError('currency_code_already_exists');
        }
        store.put(
          type: 'currency',
          id: input.code,
          payload: {
            ...?live,
            ...?confirmed,
            'code': input.code,
            'name_ar': input.nameAr,
            'name_en': input.nameEn,
            'minor_unit': input.minorUnit,
            'is_active': 1,
            'source': localOnly
                ? 'owner_local_catalog'
                : 'api_confirmed_catalog',
          },
        );
        final audit =
            'currency:${db.deviceId()}:${DateTime.now().microsecondsSinceEpoch}';
        store.put(
          type: 'audit_event',
          id: audit,
          payload: {
            'id': audit,
            'actor_user_id': actor.id,
            'action': editing
                ? 'currency.metadata_updated'
                : 'currency.created',
            'entity_type': 'currency',
            'entity_id': input.code,
            'occurred_at': DateTime.now().toUtc().toIso8601String(),
            'before': live,
            'after': store.get('currency', input.code),
            'local_only': localOnly,
          },
        );
      });
      ref.invalidate(currenciesProvider);
      ref.invalidate(currencyCatalogProvider);
    }, isAllowed: () => canManage);
  }
}

SupportedCurrency validateCurrencyDefinition({
  required String code,
  required String nameAr,
  required String nameEn,
  required int minorUnit,
}) {
  final normalized = code.trim().toUpperCase();
  final ar = nameAr.trim(), en = nameEn.trim();
  if (!RegExp(r'^[A-Z]{3}$').hasMatch(normalized) ||
      ar.length < 2 ||
      ar.length > 100 ||
      en.length < 2 ||
      en.length > 100 ||
      minorUnit < 0 ||
      minorUnit > 4 ||
      RegExp(r'[\x00-\x1f\x7f]').hasMatch('$ar$en')) {
    throw const FormatException(
      'أدخل رمزًا من 3 أحرف لاتينية واسمين ودقة بين 0 و4.',
    );
  }
  return SupportedCurrency(normalized, ar, en, minorUnit: minorUnit);
}

SupportedCurrency? registeredCurrency(Map<String, dynamic> row) {
  final code = row['code'],
      ar = row['name_ar'],
      en = row['name_en'],
      digits = row['minor_unit'];
  if (row['is_active'] == false ||
      row['is_active'] == 0 ||
      code is! String ||
      ar is! String ||
      en is! String ||
      digits is! int) {
    return null;
  }
  try {
    return validateCurrencyDefinition(
      code: code,
      nameAr: ar,
      nameEn: en,
      minorUnit: digits,
    );
  } on FormatException {
    return null;
  }
}

List<SupportedCurrency> catalogDefinitions(
  Iterable<Map<String, dynamic>> rows,
) {
  final definitions = {for (final unit in supportedCurrencies) unit.code: unit};
  for (final row in rows) {
    definitions.remove('${row['code']}'.trim().toUpperCase());
    final unit = registeredCurrency(row);
    if (unit != null) definitions[unit.code] = unit;
  }
  return definitions.values.toList()..sort((a, b) => a.code.compareTo(b.code));
}

final currencyCatalogRepositoryProvider = Provider<CurrencyCatalogRepository>(
  (ref) => CurrencyCatalogRepository(ref),
);
final currencyCatalogProvider = FutureProvider<List<SupportedCurrency>>((
  ref,
) async {
  ref.watch(sessionProvider);
  ref.watch(selectedCompanyProvider);
  return ref.watch(currencyCatalogRepositoryProvider).list();
});
