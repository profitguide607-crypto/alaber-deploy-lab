import 'dart:convert';

import '../database/local_database.dart';
import '../database/local_entity_store.dart';
import 'local_offline_seed.dart';

/// Imports an explicitly selected workspace document into the local entity
/// store. No packaged catalog or company-specific seed is loaded implicitly.
class LocalWorkspaceImporter {
  const LocalWorkspaceImporter(this.database);

  final LocalDatabase database;
  static const _sourceSchemaVersion = 1;
  static const _defaultCurrencies = <Map<String, dynamic>>[
    {
      'code': 'YER',
      'minor_unit': 2,
      'name_ar': 'ريال يمني',
      'name_en': 'Yemeni Rial',
    },
    {
      'code': 'SAR',
      'minor_unit': 2,
      'name_ar': 'ريال سعودي',
      'name_en': 'Saudi Riyal',
    },
    {
      'code': 'USD',
      'minor_unit': 2,
      'name_ar': 'دولار أمريكي',
      'name_en': 'US Dollar',
    },
    {
      'code': 'AED',
      'minor_unit': 2,
      'name_ar': 'درهم إماراتي',
      'name_en': 'UAE Dirham',
    },
    {'code': 'EUR', 'minor_unit': 2, 'name_ar': 'يورو', 'name_en': 'Euro'},
  ];

  /// Imports user-supplied JSON once per opaque source identifier.
  /// Reusing [sourceId] does not overwrite local edits from a prior import.
  Future<void> importDocument(
    String document, {
    required String sourceId,
  }) async {
    if (!RegExp(r'^[A-Za-z0-9._-]{1,80}$').hasMatch(sourceId)) {
      throw ArgumentError.value(
        sourceId,
        'sourceId',
        'Use an opaque local identifier',
      );
    }
    final marker = 'workspace_import:$sourceId';
    if (database.syncMetadata(marker) == 'complete') return;

    final rows = _validatedRows(jsonDecode(document));
    final store = LocalEntityStore(database);
    _rejectExistingIds(rows);
    for (final row in rows['companies']!) {
      final currency = (row['functional_currency'] ?? row['currency'] ?? '')
          .toString();
      store.put(
        type: 'company',
        id: row['id'] as String,
        payload: {
          ...row,
          'local_only': true,
          'currency': currency.isEmpty ? 'YER' : currency,
          'functional_currency': currency.isEmpty ? 'YER' : currency,
        },
      );
    }
    for (final row in rows['warehouses']!) {
      store.put(type: 'warehouse', id: row['id'] as String, payload: row);
    }
    for (final row in rows['currencies']!) {
      store.put(type: 'currency', id: row['code'] as String, payload: row);
    }
    for (final row in _defaultCurrencies) {
      final id = row['code'] as String;
      if (store.get('currency', id) != null) continue;
      store.put(type: 'currency', id: id, payload: row);
    }
    for (final row in rows['categories']!) {
      store.put(type: 'category', id: row['id'] as String, payload: row);
    }
    for (final row in rows['brands']!) {
      store.put(type: 'brand', id: row['slug'] as String, payload: row);
    }
    for (final source in rows['products']!) {
      final product = <String, dynamic>{
        ...source,
        'id': source['product_id'],
        'category': source['category_id'],
        // An import never invents verified price or stock values.
        'availability_known': false,
        'inventory_quantity': null,
        'price_minor': null,
        'price_confirmed': false,
      };
      final id = product['id'] as String;
      final slug = product['slug'] as String;
      store.put(type: 'product', id: id, payload: product);
      store.put(type: 'product_detail', id: slug, payload: product);
      store.put(
        type: 'admin_product',
        id: '${product['company_id']}:$id',
        payload: product,
      );
    }
    _writeImageRows(store, rows['products']!);
    _grantLocalAdmin(
      store,
      rows['companies']!.map((row) => row['id'] as String),
    );
    database.setSyncMetadata(marker, 'complete');
  }

  void _writeImageRows(
    LocalEntityStore store,
    Iterable<Map<String, dynamic>> products,
  ) {
    for (final product in products) {
      final productId = (product['product_id'] ?? product['id'])?.toString();
      final companyId = product['company_id']?.toString();
      final images = product['images'];
      if (productId == null || companyId == null || images is! List) continue;
      for (final row in images.whereType<Map>()) {
        final image = row.cast<String, dynamic>();
        final slug = (product['slug'] ?? productId).toString();
        final id = (image['id'] ?? 'image:$slug').toString();
        store.put(
          type: 'admin_image',
          id: '$companyId:$productId:$id',
          payload: {
            ...image,
            'id': id,
            'company_id': companyId,
            'product_id': productId,
            '_scope': '$companyId:$productId',
            'local_only': true,
            'is_primary': image['is_primary'] == true ? 1 : 0,
          },
        );
      }
    }
  }

  void _grantLocalAdmin(LocalEntityStore store, Iterable<String> companyIds) {
    final user = store.get('session_user', defaultAdminUserId);
    if (user == null) return;
    final roles = (user['companyRoles'] as List? ?? const [])
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
    const permissions = [
      'companies:manage',
      'catalog:read',
      'catalog:write',
      'orders:read',
      'orders:write',
      'screen:permissions',
      'inventory:write',
      'purchasing:write',
      'reports:read',
      'accounting:read',
      'accounting:write',
      'payments:write',
      'marketplace:manage',
    ];
    for (final companyId in companyIds) {
      if (roles.any((row) => row['companyId'] == companyId)) continue;
      roles.add({
        'companyId': companyId,
        'roles': ['admin', 'owner'],
        'permissions': permissions,
      });
    }
    store.put(
      type: 'session_user',
      id: defaultAdminUserId,
      payload: {...user, 'companyRoles': roles},
    );
  }

  Map<String, List<Map<String, dynamic>>> _validatedRows(Object? document) {
    if (document is! Map<String, dynamic> ||
        document['schema_version'] != _sourceSchemaVersion) {
      throw const FormatException('Unsupported workspace document');
    }

    const keys = [
      'companies',
      'warehouses',
      'currencies',
      'categories',
      'brands',
      'products',
    ];
    const requiredNonEmpty = {
      'companies',
      'warehouses',
      'categories',
      'products',
    };
    final result = <String, List<Map<String, dynamic>>>{};
    for (final key in keys) {
      final entries = document[key];
      if (entries is! List ||
          (requiredNonEmpty.contains(key) && entries.isEmpty) ||
          entries.any((row) => row is! Map)) {
        throw FormatException('Workspace $key must be a list of objects');
      }
      result[key] = entries
          .map((row) => (row as Map).cast<String, dynamic>())
          .toList(growable: false);
    }

    _requireUnique(result['companies']!, 'id', 'companies');
    _requireUnique(result['warehouses']!, 'id', 'warehouses');
    _requireUnique(result['currencies']!, 'code', 'currencies');
    _requireUnique(result['categories']!, 'id', 'categories');
    _requireUnique(result['brands']!, 'slug', 'brands');
    _requireUnique(result['products']!, 'product_id', 'products');
    _requireUnique(result['products']!, 'slug', 'products');

    final companyIds = result['companies']!.map((row) => row['id']).toSet();
    final categoryCompanies = {
      for (final row in result['categories']!) row['id']: row['company_id'],
    };
    final warehouseCompanies = {
      for (final row in result['warehouses']!) row['id']: row['company_id'],
    };
    for (final row in [...result['categories']!, ...result['warehouses']!]) {
      if (!companyIds.contains(row['company_id'])) {
        throw const FormatException(
          'Workspace reference belongs to an unknown company',
        );
      }
    }
    for (final product in result['products']!) {
      if (!companyIds.contains(product['company_id']) ||
          categoryCompanies[product['category_id']] != product['company_id'] ||
          warehouseCompanies[product['warehouse_id']] !=
              product['company_id']) {
        throw const FormatException(
          'Workspace product references an unknown or cross-company record',
        );
      }
    }
    return result;
  }

  void _rejectExistingIds(Map<String, List<Map<String, dynamic>>> rows) {
    final ids = <(String, String)>{};
    void add(String type, Object? id) {
      if (id is String) ids.add((type, id));
    }

    for (final row in rows['companies']!) {
      add('company', row['id']);
    }
    for (final row in rows['warehouses']!) {
      add('warehouse', row['id']);
    }
    for (final row in rows['currencies']!) {
      add('currency', row['code']);
    }
    for (final row in rows['categories']!) {
      add('category', row['id']);
    }
    for (final row in rows['brands']!) {
      add('brand', row['slug']);
    }
    for (final row in rows['products']!) {
      final id = row['product_id'];
      final slug = row['slug'];
      add('product', id);
      add('product_detail', slug);
      if (id is String && row['company_id'] is String) {
        add('admin_product', '${row['company_id']}:$id');
        final images = row['images'];
        if (images is List) {
          for (final raw in images.whereType<Map>()) {
            final image = raw.cast<String, dynamic>();
            final imageId = (image['id'] ?? 'image:${slug ?? id}').toString();
            add('admin_image', '${row['company_id']}:$id:$imageId');
          }
        }
      }
    }
    for (final (type, id) in ids) {
      if (database.entityRecord(type, id) != null) {
        throw FormatException(
          'Workspace import would overwrite existing $type record',
        );
      }
    }
  }

  void _requireUnique(
    List<Map<String, dynamic>> rows,
    String key,
    String section,
  ) {
    final seen = <String>{};
    for (final row in rows) {
      final value = row[key];
      if (value is! String || value.trim().isEmpty || !seen.add(value)) {
        throw FormatException(
          'Workspace $section has a missing or duplicate $key',
        );
      }
    }
  }
}
