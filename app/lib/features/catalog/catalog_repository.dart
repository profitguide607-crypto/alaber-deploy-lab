import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/repository_write_scope.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/database/offline_repository_support.dart';
import '../../core/local_offline/local_first_contract.dart';
import '../../core/session/session_providers.dart';
import '../../core/sync/sync_providers.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/local_offline/local_offline_config.dart';
import 'catalog_models.dart';
import 'catalog_company_read_access.dart';
import 'catalog_read_cache.dart';
import 'storefront_query.dart';
import 'local_storefront_projection.dart';

export 'catalog_models.dart';

part 'catalog_repository_helpers.dart';
part 'catalog_providers.dart';
part 'catalog_repository_implementation.dart';

/// Preserve the existing repository/provider API; implementation lives once
/// in a private part and all public/quiet refresh entry points retain context.
class CatalogRepository extends _CatalogRepositoryImplementation {
  CatalogRepository(super.ref);
  Future<T> _scoped<T>(Future<T> Function() work) =>
      runRepositoryWork(_ref, work);
  @override
  Future<List<StoreCompany>> companies() => _scoped(() => super.companies());
  @override
  Future<List<CurrencyUnit>> currencies() => _scoped(() => super.currencies());
  @override
  Future<List<CatalogCategory>> categories() =>
      _scoped(() => super.categories());
  @override
  Future<List<StoreWarehouse>> warehouses(String companyId) =>
      _scoped(() => super.warehouses(companyId));
  @override
  Future<List<CatalogBrand>> brands() => _scoped(() => super.brands());
  @override
  Future<List<StoreCompany>> _refreshCompanies() =>
      _scoped(() => super._refreshCompanies());
  @override
  Future<List<StoreWarehouse>> _refreshWarehouses(String companyId) =>
      _scoped(() => super._refreshWarehouses(companyId));
  @override
  Future<List<StoreProduct>> products({
    String? companyId,
    String? warehouseId,
    String? query,
    String? category,
    String? brand,
    int? minPriceMinor,
    int? maxPriceMinor,
    String sort = 'newest',
    bool inStockOnly = false,
    int offset = 0,
  }) => _scoped(
    () => super.products(
      companyId: companyId,
      warehouseId: warehouseId,
      query: query,
      category: category,
      brand: brand,
      minPriceMinor: minPriceMinor,
      maxPriceMinor: maxPriceMinor,
      sort: sort,
      inStockOnly: inStockOnly,
      offset: offset,
    ),
  );
  @override
  Future<Map<String, dynamic>> product(
    String slug, {
    String? companyId,
    String? warehouseId,
  }) => _scoped(
    () => super.product(slug, companyId: companyId, warehouseId: warehouseId),
  );
}
