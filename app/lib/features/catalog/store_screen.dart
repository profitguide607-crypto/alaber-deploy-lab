import '../../core/widgets/header_tools.dart';

import 'dart:async';


import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/localization/app_strings.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/routing/responsive_shell.dart';
import '../../core/theme/app_theme.dart';
import 'catalog_repository.dart';
import 'store_components.dart';
import 'store_filter_sheet.dart';
import 'store_browse_widgets.dart';
import 'storefront_repository.dart';
import 'storefront_settings.dart';
import 'storefront_cards.dart';
import 'storefront_refresh.dart';
import 'store_header_menu.dart';

class StoreScreen extends ConsumerStatefulWidget {
  const StoreScreen({
    super.key,
    this.initialCategory,
    this.focusSearch = false,
  });
  final bool focusSearch;
  final String? initialCategory;

  @override
  ConsumerState<StoreScreen> createState() => _StoreScreenState();
}

class _StoreScreenState extends ConsumerState<StoreScreen> {
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  bool _focusRequested = false;
  String? _category;
  String? _routeCategory;
  String _query = '';
  int _offset = 0;
  Timer? _searchDebounce;
  String? _observedCompany;
  String? _refreshNotice;
  Timer? _refreshTimer;
  int _scopeGeneration = 0;
  CatalogStoreFilters _filters = const CatalogStoreFilters();
  StoreProductDensity _density = StoreProductDensity.standard;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _refreshTimer?.cancel();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    if (widget.focusSearch && !_focusRequested) {
      _focusRequested = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _searchFocus.requestFocus();
      });
    }
    if (!widget.focusSearch) _focusRequested = false;
    final companies = ref.watch(companiesProvider);
    final selected = ref.watch(selectedCompanyProvider);
    if (_observedCompany != selected) {
      _observedCompany = selected;
      _scopeGeneration++;
      _searchDebounce?.cancel();
      _category = null;
      _filters = const CatalogStoreFilters();
      _offset = 0;
    }
    if (_routeCategory != widget.initialCategory) {
      _routeCategory = widget.initialCategory;
      final value = widget.initialCategory;
      _category =
          value != null && RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$').hasMatch(value)
          ? value
          : null;
      _offset = 0;
    }
    final warehouses = ref.watch(warehousesProvider(selected ?? ''));
    final selectedWarehouse = ref.watch(selectedWarehouseProvider);
    final company = companies.asData?.value
        .where((item) => item.id == selected)
        .firstOrNull;
    final currencies =
        ref.watch(currenciesProvider).asData?.value ?? const <CurrencyUnit>[];
    final currencyUnit = currencies
        .where((unit) => unit.code == company?.currency)
        .firstOrNull;
    final productQuery = CatalogQuery(
      companyId: selected,
      warehouseId: selected == null ? null : selectedWarehouse,
      text: _query,
      category: _category,
      brand: _filters.brand,
      minPriceMinor: _filters.minPriceMinor,
      maxPriceMinor: _filters.maxPriceMinor,
      sort: _filters.sort,
      inStockOnly: _filters.inStockOnly,
      offset: _offset,
    );
    final products = ref.watch(productsProvider(productQuery));
    final storefront = selected == null
        ? null
        : ref.watch(storefrontProvider(selected));
    final categories =
        ref.watch(categoriesProvider).asData?.value ??
        const <CatalogCategory>[];

    if (selected == null &&
        companies.hasValue &&
        companies.value!.length == 1) {
      final companyId = companies.value!.single.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || ref.read(selectedCompanyProvider) != null) return;
        ref.read(selectedCompanyProvider.notifier).select(companyId);
      });
    }
    if (selected != null &&
        selectedWarehouse == null &&
        warehouses.hasValue &&
        warehouses.value!.length == 1) {
      final warehouseId = warehouses.value!.single.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            ref.read(selectedCompanyProvider) != selected ||
            ref.read(selectedWarehouseProvider) != null) {
          return;
        }
        ref.read(selectedWarehouseProvider.notifier).select(warehouseId);
      });
    }

    final tokens = Theme.of(context).extension<AberTokens>()!;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          s.isArabic ? 'المتجر' : 'Store',
          style: TextStyle(
                    fontWeight: FontWeight.w800,
                    // R171: ذهبي نهاراً/أبيض ليلاً لعناصر الشاشة الرئيسية للمتجر فقط.
                    color: Theme.of(context).colorScheme.brightness == Brightness.dark
                        ? Colors.white
                        : const Color(0xFFD4AF37),
                  ),
        ),
        actions: [const HeaderTools(), const StoreHeaderMenu()],
      ),
      body: Scrollbar(
        thumbVisibility: true,
        child: RefreshIndicator(
          onRefresh: () async {
            final generation = _scopeGeneration;
            bool current() =>
                mounted &&
                generation == _scopeGeneration &&
                selected == ref.read(selectedCompanyProvider);
            setState(
              () => _refreshNotice = s.isArabic
                  ? 'جارٍ تحديث الصفحة وفحص المزامنة…'
                  : 'Refreshing and checking sync…',
            );
            try {
              final message = await refreshStorefront(
                ref,
                selected,
                s.isArabic,
                current,
              );
              if (current()) setState(() => _refreshNotice = message);
            } finally {
              if (mounted) {
                _refreshTimer?.cancel();
                _refreshTimer = Timer(const Duration(seconds: 5), () {
                  if (mounted) setState(() => _refreshNotice = null);
                });
              }
            }
          },
          child: ListView(
            key: const PageStorageKey<String>('store_scroll'),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.symmetric(
              horizontal: StoreGridLayout.pagePadding(
                MediaQuery.sizeOf(context).width,
                tokens.pagePadding,
              ),
              vertical: tokens.pagePadding,
            ),
            children: [
              if (_refreshNotice != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(_refreshNotice!),
                  ),
                ),
              StorefrontCards(
                settings:
                    storefront?.asData?.value.settings ??
                    const StorefrontSettings(),
                companyName: company?.nameFor(s.isArabic) ?? '',
                categories: categories,
                onCategory: (slug) => setState(() {
                  _category = slug;
                  _offset = 0;
                }),
              ),
              const SizedBox(height: 20),
              StoreScopeControls(
                companies: companies,
                selectedCompany: selected,
                warehouses: warehouses,
                selectedWarehouse: selectedWarehouse,
                retryCompanies: () => ref.invalidate(companiesProvider),
                retryWarehouses: () => ref.invalidate(warehousesProvider(selected ?? '')),
                onManageWarehouses: () => context.push('/admin/inventory'),
                onCompanyChanged: (id) {
                  ref.read(selectedCompanyProvider.notifier).select(id);
                  ref.read(selectedWarehouseProvider.notifier).select(null);
                  ref.invalidate(productsProvider);
                  setState(() {
                    _offset = 0;
                    _filters = const CatalogStoreFilters();
                  });
                },
                onWarehouseChanged: (id) {
                  ref.read(selectedWarehouseProvider.notifier).select(id);
                  setState(() => _offset = 0);
                },
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _search,
                      focusNode: _searchFocus,
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: s.searchHint,
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: IconButton(
                          tooltip: s.clearSearch,
                          icon: const Icon(Icons.clear),
                          onPressed: _clearSearch,
                        ),
                      ),
                      onChanged: _scheduleSearch,
                      onSubmitted: _applySearch,
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: '${s.filters} (${_filters.activeCount})',
                    onPressed: () => _openFilters(currencyUnit),
                    icon: Icon(
                      _filters.activeCount == 0 ? Icons.tune : Icons.filter_alt,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              StoreCategoriesRow(
                selected: _category,
                onSelected: (value) => setState(() {
                  _category = value;
                  _offset = 0;
                }),
              ),
              const SizedBox(height: 12),
              if (_query.isNotEmpty ||
                  _category != null ||
                  _filters.activeCount > 0)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (_query.isNotEmpty)
                      InputChip(label: Text(_query), onDeleted: _clearSearch),
                    if (_category != null)
                      InputChip(
                        label: Text(_category!),
                        onDeleted: () => setState(() {
                          _category = null;
                          _offset = 0;
                        }),
                      ),
                    if (_filters.activeCount > 0)
                      ActionChip(
                        label: Text('${s.filters} (${_filters.activeCount})'),
                        onPressed: () => _openFilters(currencyUnit),
                      ),
                    TextButton(
                      onPressed: _resetBrowse,
                      child: Text(s.clearFilters),
                    ),
                  ],
                ),
              const SizedBox(height: 18),
              products.when(
                loading: () => const StoreLoadingGrid(),
                error: (error, _) => StoreInlineError(
                  message: s.networkError,
                  retry: () => ref.invalidate(productsProvider(productQuery)),
                ),
                data: (items) => items.isEmpty
                    ? Column(
                        children: [
                          StoreEmptyResults(
                            filtered:
                                _query.isNotEmpty ||
                                _category != null ||
                                _filters.activeCount > 0,
                            onReset: _resetBrowse,
                          ),
                          if (_offset > 0)
                            TextButton(
                              onPressed: () => setState(
                                () =>
                                    _offset = (_offset - 30).clamp(0, _offset),
                              ),
                              child: Text(s.previous),
                            ),
                        ],
                      )
                    : LayoutBuilder(
                        builder: (context, constraints) {
                          final width = constraints.maxWidth;
                          final columns = StoreGridLayout.columns(width, density: _density);
                          final spacing = width < AberBreakpoints.tablet
                              ? 10.0
                              : 14.0;
                          return Column(
                            children: [
                              Align(
                                alignment: AlignmentDirectional.centerEnd,
                                child: StoreProductDensityControl(
                                  value: _density,
                                  onChanged: (value) => setState(() => _density = value),
                                ),
                              ),
                              const SizedBox(height: 8),
                              GridView.builder(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: items.length,
                                gridDelegate:
                                    SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: columns,
                                      mainAxisExtent: StoreGridLayout.extent(
                                        width,
                                        MediaQuery.textScalerOf(context).scale(16) / 16,
                                        density: _density,
                                      ),
                                      crossAxisSpacing: spacing,
                                      mainAxisSpacing: spacing,
                                    ),
                                itemBuilder: (context, index) => StoreProductCard(product: items[index], density: _density),
                              ),
                              StorePageControls(
                                offset: _offset,
                                count: items.length,
                                onPrevious: () => setState(() => _offset -= 30),
                                onNext: () => setState(() => _offset += 30),
                              ),
                            ],
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _scheduleSearch(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(
      const Duration(milliseconds: 320),
      () => _applySearch(value),
    );
  }

  void _applySearch(String value) {
    _searchDebounce?.cancel();
    if (!mounted) return;
    final next = value.trim();
    if (next == _query) return;
    setState(() {
      _query = next;
      _offset = 0;
    });
  }

  void _clearSearch() {
    _searchDebounce?.cancel();
    _search.clear();
    _applySearch('');
  }

  void _resetBrowse() {
    _searchDebounce?.cancel();
    _search.clear();
    setState(() {
      _query = '';
      _category = null;
      _offset = 0;
      _filters = const CatalogStoreFilters();
    });
  }

  Future<void> _openFilters(CurrencyUnit? currency) async {
    final generation = _scopeGeneration,
        company = ref.read(selectedCompanyProvider);
    final filters = await showModalBottomSheet<CatalogStoreFilters>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => StoreFilterSheet(initial: _filters, currency: currency),
    );
    if (filters == null ||
        !mounted ||
        generation != _scopeGeneration ||
        company != ref.read(selectedCompanyProvider)) {
      return;
    }
    setState(() {
      _filters = filters;
      _offset = 0;
    });
  }
}
