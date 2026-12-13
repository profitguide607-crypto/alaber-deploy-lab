part of 'catalog_repository.dart';

final catalogRepositoryProvider = Provider<CatalogRepository>(
  (ref) => CatalogRepository(ref),
);
final companiesProvider = FutureProvider<List<StoreCompany>>((ref) async {
  ref.watch(selectedCompanyProvider);
  ref.watch(syncDataRevisionProvider);
  await ref.watch(sessionProvider.future);
  return ref.watch(catalogRepositoryProvider).companies();
});
final currenciesProvider = FutureProvider<List<CurrencyUnit>>((ref) async {
  ref.watch(syncDataRevisionProvider);
  await ref.watch(sessionProvider.future);
  ref.watch(selectedCompanyProvider);
  return ref.watch(catalogRepositoryProvider).currencies();
});
final warehousesProvider = FutureProvider.family<List<StoreWarehouse>, String>((
  ref,
  companyId,
) async {
  ref.watch(syncDataRevisionProvider);
  await ref.watch(sessionProvider.future);
  return ref.watch(catalogRepositoryProvider).warehouses(companyId);
});
final catalogBrandsProvider = FutureProvider<List<CatalogBrand>>((ref) async {
  ref.watch(syncDataRevisionProvider);
  await ref.watch(sessionProvider.future);
  ref.watch(selectedCompanyProvider);
  return ref.watch(catalogRepositoryProvider).brands();
});
final categoriesProvider = FutureProvider<List<CatalogCategory>>((ref) async {
  ref.watch(syncDataRevisionProvider);
  await ref.watch(sessionProvider.future);
  ref.watch(selectedCompanyProvider);
  return ref.watch(catalogRepositoryProvider).categories();
});
final productsProvider =
    FutureProvider.family<List<StoreProduct>, CatalogQuery>((ref, query) async {
      ref.watch(syncDataRevisionProvider);
      await ref.watch(sessionProvider.future);
      return ref
          .watch(catalogRepositoryProvider)
          .products(
            companyId: query.companyId,
            warehouseId: query.warehouseId,
            query: query.text,
            category: query.category,
            brand: query.brand,
            minPriceMinor: query.minPriceMinor,
            maxPriceMinor: query.maxPriceMinor,
            sort: query.sort,
            inStockOnly: query.inStockOnly,
            offset: query.offset,
          );
    });
