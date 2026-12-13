import 'dart:convert';
import 'dart:typed_data';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import 'local_data_backup_service.dart';

/// A deliberately partial company archive: presentation fields only. This
/// format cannot be restored by the workspace SQLite restore path.
class CompanyProfileBackup {
  const CompanyProfileBackup();

  static const maxFileBytes = 32 * 1024;
  static const _format = 'alaber-company-profile-v1';
  static const _fields = <String, int>{
    'name_ar': 200,
    'name_en': 200,
    'address_line': 500,
    'city': 200,
    'country_code': 2,
  };

  Map<String, dynamic> _company(LocalEntityStore store, String id) {
    final company = store.get('company', id);
    if (id.isEmpty ||
        company?['id'] != id ||
        company?['local_only'] != true ||
        company?['is_active'] == false ||
        company?['is_active'] == 0) {
      throw StateError('company_profile_backup_local_company_required');
    }
    return company!;
  }

  Map<String, Object?> _validatedFields(Object? value) {
    if (value is! Map<String, dynamic> || value.length != _fields.length) {
      throw const FormatException('company_profile_backup_invalid_fields');
    }
    for (final entry in _fields.entries) {
      final field = value[entry.key];
      if (!value.containsKey(entry.key) ||
          (field != null && (field is! String || field.length > entry.value))) {
        throw const FormatException('company_profile_backup_invalid_fields');
      }
    }
    return Map<String, Object?>.of(value);
  }

  Future<Uint8List> export(
    LocalDatabase db,
    String companyId,
    String password,
  ) {
    if (!db.isMaintenanceActive) throw StateError('maintenance_required');
    final store = LocalEntityStore(db);
    final company = _company(store, companyId);
    // Read only the canonical company row. Do not serialize profile caches,
    // image references, credentials, transaction records, or unknown fields.
    final fields = _validatedFields({
      for (final key in _fields.keys) key: company[key],
    });
    return const LocalDataBackupService().encryptBytes(
      Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'format': _format,
            'companyId': companyId,
            'deviceId':
                db.syncMetadata('device_id') ??
                (throw StateError('company_profile_backup_device_required')),
            'fields': fields,
          }),
        ),
      ),
      password,
    );
  }

  Future<void> restore(
    LocalDatabase db,
    String companyId,
    List<int> encrypted,
    String password, {
    required bool Function() isCurrent,
  }) async {
    if (!db.isMaintenanceActive) throw StateError('maintenance_required');
    if (encrypted.length > maxFileBytes) {
      throw const FormatException('company_profile_backup_too_large');
    }
    final document = await const LocalDataBackupService().decryptDocument(
      encrypted,
      password,
    );
    if (document['format'] != _format || document.length != 4) {
      throw const FormatException('company_profile_backup_invalid_format');
    }
    if (document['companyId'] != companyId) {
      throw StateError('company_profile_backup_company_mismatch');
    }
    final device = db.syncMetadata('device_id');
    if (device == null || document['deviceId'] != device) {
      throw StateError('company_profile_backup_device_mismatch');
    }
    final fields = _validatedFields(document['fields']);
    if (!isCurrent()) {
      throw StateError('company_profile_backup_context_changed');
    }
    db.transaction(() {
      final store = LocalEntityStore(db);
      final company = _company(store, companyId);
      const types = ['company', 'company_profile'];
      for (final type in types) {
        if (db.hasOutstandingSyncOperation(type, companyId)) {
          throw StateError('company_profile_backup_pending_sync');
        }
      }
      Map<String, dynamic> merge(Map<String, dynamic> row) {
        final merged = {...row, ...fields};
        // Keep retained aliases consistent in both rows, not just the cache.
        for (final (local, alias) in const [
          ('name_ar', 'nameAr'),
          ('name_en', 'nameEn'),
          ('address_line', 'addressLine'),
          ('country_code', 'countryCode'),
        ]) {
          if (merged.containsKey(alias)) merged[alias] = fields[local];
        }
        return merged;
      }

      final cached = store.get('company_profile', companyId);
      store.put(type: 'company', id: companyId, payload: merge(company));
      if (cached != null) {
        store.put(
          type: 'company_profile',
          id: companyId,
          payload: merge(cached),
        );
      }
    });
  }
}
