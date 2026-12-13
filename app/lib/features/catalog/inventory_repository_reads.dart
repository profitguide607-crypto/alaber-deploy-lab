part of 'inventory_admin_repository.dart';

// Read projection extracted without semantic changes; wider read/cache review remains open.
extension _InventoryRepositoryReads on InventoryAdminRepository {
  List<Map<String, dynamic>> _rows(Object? value) =>
      (value is List ? value : const [])
          .whereType<Map>()
          .map((e) => e.cast<String, dynamic>())
          .toList();
  Future<List<Map<String, dynamic>>> _read(
    String path,
    String type,
    String scope, {
    Map<String, dynamic>? query,
    String? localOnlyCompanyId,
  }) async {
    final local = await _local;
    final cached = local.store
        .list(type)
        .where((r) => _matchesScope(r, scope))
        .toList();
    if (localOnlyCompanyId != null && _isLocalOnly(local, localOnlyCompanyId)) {
      final permission = type == 'inventory_valuation'
          ? 'reports:read'
          : 'inventory:write';
      await _ref
          .read(localFinancialReportsProvider)
          .authorize(localOnlyCompanyId, permission: permission);
      final projection = InventoryLocalProjection(local.store);
      if (type == 'inventory_valuation') {
        return projection.valuation(localOnlyCompanyId);
      }
      if (type == 'stock_variant') {
        return _filter(projection.variants(localOnlyCompanyId), query);
      }
      if (type == 'inventory_movement') {
        final warehouse = scope.substring(localOnlyCompanyId.length + 1);
        return [
          ...cached,
          ...projection.movements(localOnlyCompanyId, warehouse),
        ];
      }
      return _filter(cached, query);
    }
    if (cached.isNotEmpty) {
      unawaited(_refreshQuiet(path, type, scope, query));
      return _filter(cached, query);
    }
    return _refresh(path, type, scope, query);
  }

  Future<List<Map<String, dynamic>>> _refresh(
    String path,
    String type,
    String scope,
    Map<String, dynamic>? query,
  ) async {
    try {
      final rows = _rows(
        (await _ref
                .read(dioProvider)
                .get<List<dynamic>>(path, queryParameters: query))
            .data,
      );
      final local = await _local;
      for (final row in rows) {
        final id =
            row['id']?.toString() ??
            row['variant_id']?.toString() ??
            '${rows.indexOf(row)}';
        local.store.put(
          type: type,
          id: '$scope:$id',
          payload: {...row, '_scope': scope},
        );
      }
      return rows;
    } on DioException catch (e) {
      if (!_offline(e)) rethrow;
      return _filter(
        (await _local).store
            .list(type)
            .where((r) => _matchesScope(r, scope))
            .toList(),
        query,
      );
    }
  }

  bool _matchesScope(Map<String, dynamic> row, String scope) {
    final normalizedScope = scope.trim();
    final parts = normalizedScope.split(':');
    final companyId = row['company_id'] ?? row['companyId'];
    final warehouseId = row['warehouse_id'] ?? row['warehouseId'];
    if (companyId?.toString() == normalizedScope ||
        row['_scope']?.toString() == normalizedScope ||
        row['_scoped']?.toString() == normalizedScope) {
      return true;
    }
    if (parts.length > 1 &&
        companyId?.toString() == parts.first &&
        warehouseId?.toString() == parts.sublist(1).join(':')) {
      return true;
    }
    for (final entry in row.entries) {
      if (!entry.key.toString().startsWith('_scoped')) continue;
      final value = entry.value;
      if (value is Map) {
        final nestedCompany =
            value['company_id'] ?? value['companyId'] ?? value['scope'];
        if (nestedCompany?.toString() == normalizedScope) return true;
      } else if (value is Iterable) {
        if (value.any((item) => item?.toString() == normalizedScope)) {
          return true;
        }
      } else if (value?.toString() == normalizedScope) {
        return true;
      }
    }
    return false;
  }

  Future<void> _refreshQuiet(
    String path,
    String type,
    String scope,
    Map<String, dynamic>? query,
  ) async {
    try {
      await _refresh(path, type, scope, query);
    } catch (_) {}
  }

  List<Map<String, dynamic>> _filter(
    List<Map<String, dynamic>> rows,
    Map<String, dynamic>? query,
  ) {
    final text = query?['q']?.toString().trim().toLowerCase();
    if (text == null || text.isEmpty) return rows;
    return rows
        .where(
          (row) => row.values.any(
            (value) => value.toString().toLowerCase().contains(text),
          ),
        )
        .toList();
  }
}
