part of 'local_database.dart';

const _companyBusinessLegacyFormat = 'alaber-company-business-preview-v1';
const _companyBusinessFormat = 'alaber-company-business-recovery-v2';
const _companyBusinessAdditionalTypes = {
  'delivery_category',
  'company_accounting_policy',
  'supplier_partner',
  'local_refund_request',
  'local_refund_event',
  'local_fiscal_close',
  'local_fiscal_opening',
  'local_fiscal_period',
};
const _companyBusinessV2Types = {
  ..._companyBusinessTypes,
  ..._companyBusinessAdditionalTypes,
};
// Explicit first tranche. Never copy unknown entity types, cached responses,
// account credentials, or operation queues by inferring ownership from IDs.
const _companyBusinessTypes = {
  'company',
  'company_profile',
  'warehouse',
  'product',
  'customer',
  'order',
  'local_sales_invoice',
  'sales_return',
  'receipt_voucher',
  'payment_receipt',
  'ledger_account',
  'catalog_stock_move',
  'catalog_journal_entry',
  'purchase_invoice',
  'purchase_return',
  'supplier_ledger_entry',
};
const _companyScopeFields = {'company_id', 'companyId', '_company'};

extension LocalCompanyBusinessBackup on LocalDatabase {
  void _requireCompanyBackupContext() {
    _requireMaintenance();
    final permit = Zone.current[_maintenanceZoneKey] as _WriteContext?;
    if (!identical(permit?.database, this) ||
        !identical(permit?.token, _maintenanceLease)) {
      throw StateError('company_backup_maintenance_required');
    }
    _assertWriteAllowed();
    if (_database.select(
          "SELECT 1 FROM sync_operations WHERE status<>? LIMIT 1",
          [SyncOperationStatus.applied],
        ).isNotEmpty ||
        _database
            .select(
              'SELECT 1 FROM sync_conflicts WHERE resolved_at_ms IS NULL LIMIT 1',
            )
            .isNotEmpty) {
      throw StateError('company_backup_sync_requires_review');
    }
  }

  bool _companyBackupOwns(Map<String, Object?> row, String companyId) {
    final type = row['entity_type'];
    if (!_companyBusinessV2Types.contains(type)) return false;
    if (type == 'company' && row['entity_id'] != companyId) return false;
    final payload = jsonDecode(row['payload_json'] as String);
    if (payload is! Map) return false;
    final scopes = _companyScopeFields
        .where(payload.containsKey)
        .map((k) => payload[k])
        .toList();
    if (type == 'company' || type == 'company_profile') {
      if (row['entity_id'] != companyId) return false;
      if (type == 'company' &&
          (payload['id'] != companyId || payload['local_only'] != true)) {
        return false;
      }
    } else if (!scopes.contains(companyId)) {
      return false;
    }
    // Reject conflicting or nested foreign company scope, never guess which
    // marker wins. Bound recursion on imported and existing records.
    bool consistent(Object? value, int depth) {
      if (depth > 48) return false;
      if (value is Map) {
        return value.entries.every(
          (entry) => _companyScopeFields.contains(entry.key)
              ? entry.value == companyId
              : consistent(entry.value, depth + 1),
        );
      }
      if (value is List) {
        return value.every((item) => consistent(item, depth + 1));
      }
      return true;
    }

    return consistent(payload, 0);
  }

  List<Map<String, Object?>> _companyBackupRows(
    String companyId,
    Set<String> types, {
    bool allowMissingCompany = false,
  }) {
    if (companyId.isEmpty) throw StateError('company_backup_target_required');
    final company = entityRecord('company', companyId);
    if (company == null
        ? !allowMissingCompany
        : !_companyBackupOwns(company, companyId) || company['deleted'] != 0) {
      throw StateError('company_backup_local_company_required');
    }
    final args = types.toList();
    final marks = List.filled(args.length, '?').join(',');
    final all = _database.select(
      'SELECT * FROM entity_records WHERE entity_type IN ($marks) ORDER BY entity_type,entity_id LIMIT ?',
      [...args, _localBackupMaxRows + 1],
    );
    if (all.length > _localBackupMaxRows) {
      throw StateError('company_backup_row_limit');
    }
    return [
      for (final row in all)
        if (_companyBackupOwns(row, companyId)) Map<String, Object?>.of(row),
    ];
  }

  String _companyBackupDevice() {
    final id = syncMetadata('device_id');
    if (id == null || id.isEmpty) {
      throw StateError('company_backup_device_required');
    }
    return crypto.sha256.convert(utf8.encode(id)).toString();
  }

  Map<String, Object?> createCompanyBusinessBackupPreview(
    String companyId, {
    bool portable = false,
  }) {
    _requireCompanyBackupContext();
    final rows = _companyBackupRows(companyId, _companyBusinessV2Types);
    if (portable) _validateIndependentCompanyDependencies(rows);
    return {
      'format': _companyBusinessFormat,
      'schema': localSchemaVersion,
      'companyId': companyId,
      'deviceHash': _companyBackupDevice(),
      'rows': rows,
    };
  }

  /// Verifies exact round-trip parity. This deliberately performs no writes.
  int verifyCompanyBusinessBackupPreview(
    String companyId,
    Map<String, dynamic> document,
  ) => _planCompanyBackup(companyId, document, recoverMissing: false).length;

  /// Restricted recovery: reinstate missing records only. Never overwrite a
  /// conflicting record, delete later work, or replay sync from an archive.
  int recoverMissingCompanyBusinessRows(
    String companyId,
    Map<String, dynamic> document,
  ) {
    final missing = _planCompanyBackup(
      companyId,
      document,
      recoverMissing: true,
    );
    return _insertCompanyBackupRows(missing, () {
      verifyCompanyBusinessBackupPreview(companyId, document);
    });
  }

  bool get canImportIndependentCompanyArchive =>
      !_closed &&
      _database.select('SELECT 1 FROM entity_records LIMIT 1').isEmpty &&
      _database.select('SELECT 1 FROM sync_operations LIMIT 1').isEmpty &&
      _database.select('SELECT 1 FROM sync_conflicts LIMIT 1').isEmpty;

  /// Set only after a successful independent import; not archive authority.
  String? get independentlyRestoredCompanyId =>
      syncMetadata('independently_restored_company_id');

  /// Disaster-recovery path for an uninitialized database only.
  /// The file boundary must verify a separately retained encrypted-file digest
  /// before calling this. This is not a company creation or merge UI.
  int importCompanyBusinessArchiveIntoEmptyDatabase(
    String companyId,
    Map<String, dynamic> document,
  ) {
    _requireCompanyBackupContext();
    if (!canImportIndependentCompanyArchive) {
      throw StateError('company_archive_destination_not_empty');
    }
    final rows = _planCompanyBackup(
      companyId,
      document,
      recoverMissing: true,
      emptyImport: true,
    );
    _validateIndependentCompanyDependencies(rows);
    return _insertCompanyBackupRows(rows, () {
      final actual = _companyBackupRows(companyId, _companyBusinessV2Types);
      if (actual.length != rows.length ||
          rows.any((row) {
            final stored = entityRecord(
              row['entity_type'] as String,
              row['entity_id'] as String,
            );
            return stored == null ||
                row.keys.any((key) => stored[key] != row[key]);
          })) {
        throw StateError('company_archive_verification_failed');
      }
      setSyncMetadata('independently_restored_company_id', companyId);
    });
  }

  int _insertCompanyBackupRows(
    List<Map<String, Object?>> missing,
    void Function() verify,
  ) {
    if (missing.isEmpty) return 0;
    return transaction(() {
      final columns = _localBackupColumns['entity_records']!;
      final insert = _database.prepare(
        'INSERT INTO entity_records(${columns.join(',')}) '
        'VALUES(${List.filled(columns.length, '?').join(',')})',
      );
      try {
        for (final row in missing) {
          insert.execute([for (final column in columns) row[column]]);
        }
      } finally {
        insert.close();
      }
      verify();
      setSyncMetadata('restore_review_required', 'yes');
      return missing.length;
    });
  }

  /// Record an export witness only while every row still matches local data.
  /// This is not portable across devices or recoverable from the archive itself.
  void witnessCompanyBusinessBackup(
    String companyId,
    Map<String, dynamic> document,
  ) {
    verifyCompanyBusinessBackupPreview(companyId, document);
    setSyncMetadata(
      'company_backup_verified:$companyId',
      _companyBackupDigest(document),
    );
  }

  /// Read-only recovery targets taken from this installation, not the file.
  List<String> missingWitnessedCompanyIds() {
    if (_closed) return const [];
    const prefix = 'company_backup_verified:';
    final rows = _database.select(
      'SELECT key, value FROM sync_metadata WHERE substr(key, 1, ?) = ? ORDER BY key',
      [prefix.length, prefix],
    );
    return [
      for (final row in rows)
        if (row['key'] case final String key)
          if (key.length > prefix.length &&
              RegExp(r'^[a-f0-9]{64}$').hasMatch('${row['value']}') &&
              entityRecord('company', key.substring(prefix.length)) == null)
            key.substring(prefix.length),
    ];
  }

  String _companyBackupDigest(Map<String, dynamic> document) =>
      crypto.sha256.convert(utf8.encode(jsonEncode(document))).toString();

  List<Map<String, Object?>> _planCompanyBackup(
    String companyId,
    Map<String, dynamic> document, {
    required bool recoverMissing,
    bool emptyImport = false,
  }) {
    _requireCompanyBackupContext();
    if (document['companyId'] != companyId) {
      throw StateError('company_backup_company_mismatch');
    }
    if (emptyImport &&
        (document['format'] != _companyBusinessFormat ||
            !RegExp(r'^[a-f0-9]{64}$').hasMatch('${document['deviceHash']}'))) {
      throw const FormatException('company_archive_requires_v2');
    }
    if (!emptyImport && document['deviceHash'] != _companyBackupDevice()) {
      throw StateError('company_backup_device_mismatch');
    }
    final raw = document['rows'];
    final types = switch (document['format']) {
      _companyBusinessLegacyFormat => _companyBusinessTypes,
      _companyBusinessFormat => _companyBusinessV2Types,
      _ => throw const FormatException('company_backup_format'),
    };
    if (document['schema'] != localSchemaVersion ||
        document.length != 5 ||
        raw is! List ||
        raw.length > _localBackupMaxRows) {
      throw const FormatException('company_backup_format');
    }
    if (recoverMissing &&
        !emptyImport &&
        syncMetadata('company_backup_verified:$companyId') !=
            _companyBackupDigest(document)) {
      throw StateError('company_backup_unverified_source');
    }
    final existing = _companyBackupRows(
      companyId,
      types,
      allowMissingCompany: recoverMissing,
    );
    final keys = <(String, String)>{};
    final incoming = <Map<String, Object?>>[];
    for (final value in raw) {
      if (value is! Map<String, dynamic> ||
          value.length != _localBackupColumns['entity_records']!.length ||
          !_localBackupColumns['entity_records']!.every(value.containsKey)) {
        throw const FormatException('company_backup_row');
      }
      _validateBackupRow('entity_records', value);
      final type = value['entity_type'] as String;
      final id = value['entity_id'] as String;
      if (!types.contains(type) ||
          !_companyBackupOwns(value, companyId) ||
          !keys.add((type, id))) {
        throw const FormatException('company_backup_row_scope');
      }
      final current = entityRecord(type, id);
      if (current != null && !_companyBackupOwns(current, companyId)) {
        throw StateError('company_backup_key_collision');
      }
      if (type == 'company' && value['deleted'] != 0) {
        throw const FormatException('company_backup_company_deleted');
      }
      incoming.add(value);
    }
    if (!keys.contains(('company', companyId))) {
      throw const FormatException('company_backup_company_missing');
    }
    // A record added since export may depend on more recent financial state.
    // Do not replace or merge the archive into that divergent company graph.
    if ((!recoverMissing && keys.length != existing.length) ||
        existing.any(
          (row) => !keys.contains((row['entity_type'], row['entity_id'])),
        )) {
      throw StateError('company_backup_record_graph_changed');
    }
    final missing = <Map<String, Object?>>[];
    for (final row in incoming) {
      final type = row['entity_type'] as String;
      final id = row['entity_id'] as String;
      final current = entityRecord(type, id);
      if (current == null) {
        if (!recoverMissing ||
            _database.select(
              'SELECT 1 FROM sync_operations WHERE entity_type=? AND entity_id=? LIMIT 1',
              [type, id],
            ).isNotEmpty ||
            _database.select(
              'SELECT 1 FROM sync_conflicts WHERE entity_type=? AND entity_id=? LIMIT 1',
              [type, id],
            ).isNotEmpty) {
          throw StateError('company_backup_missing_record_requires_review');
        }
        missing.add(row);
        continue;
      }
      if (_localBackupColumns['entity_records']!.any(
        (column) => current[column] != row[column],
      )) {
        throw StateError('company_backup_aggregate_review_required');
      }
    }
    return recoverMissing ? missing : incoming;
  }
}
