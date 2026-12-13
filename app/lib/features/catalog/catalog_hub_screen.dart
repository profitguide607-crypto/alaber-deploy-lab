import '../../core/localization/app_strings.dart';
import '../../core/widgets/cart_feedback_notice.dart';
import '../../core/widgets/header_tools.dart';
import '../search/search_field.dart';
import '../../core/theme/brand_components.dart';

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/routing/app_preferences.dart';
import '../cart/commerce_repository.dart';
import '../company/company_categories_screen.dart';
import 'catalog_admin_repository.dart';
import 'catalog_write_repository.dart';
import 'catalog_company_read_access.dart';
import '../auth/auth_repository.dart';
import '../../core/session/session_providers.dart';
import 'catalog_product_media.dart';
import 'catalog_media.dart';
import 'catalog_import_export.dart';
import 'catalog_repository.dart';
import 'local_catalog_import_dialog.dart';
import 'engine/catalog_engine_models.dart';
import 'engine/catalog_engine_repository.dart';
import 'engine/catalog_pricing.dart';
import 'engine/catalog_stock.dart';

import '../../core/widgets/save_feedback.dart';
import '../../core/routing/unsaved_changes_guard.dart';
import '../../core/theme/app_theme.dart';
import 'package:app/core/widgets/status_snack.dart';

part 'catalog_hub_editor_dialog.dart';
part 'catalog_hub_editor_actions.dart';
part 'catalog_hub_reports.dart';
part 'catalog_hub_import_actions.dart';

/// محرك واحد للكتالوج: شاشة واحدة بتبويبات، والتحرير نافذة منبثقة.

class CatalogHubScreen extends ConsumerStatefulWidget {
  const CatalogHubScreen({super.key});

  @override
  ConsumerState<CatalogHubScreen> createState() => _CatalogHubScreenState();
}

class _CatalogHubScreenState extends ConsumerState<CatalogHubScreen> {
  String? _companyId;
  String? _warehouseId;
  String _query = '';
  bool _bootstrapped = false;

  @override
  Widget build(BuildContext context) {
    final engine = ref.watch(catalogEngineProvider);
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('الكتالوج'),
          actions: <Widget>[
            const HeaderTools(),
            IconButton(
              tooltip: 'استيراد وتصدير',
              icon: const Icon(Icons.swap_vert_circle_outlined),
              onPressed: _openImportExport,
            ),
            IconButton(
              tooltip: 'إدارة التصنيفات',
              icon: const Icon(Icons.account_tree_outlined),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const CompanyCategoriesScreen(),
                ),
              ),
            ),
          ],
          bottom: const TabBar(
            labelColor: AberPalette.gold,
            unselectedLabelColor: AberPalette.silver,
            indicatorColor: AberPalette.gold,
            tabs: <Widget>[
              Tab(text: 'المنتجات'),
              Tab(text: 'المخزون والترحيل'),
              Tab(text: 'الأرقام'),
            ],
          ),
        ),
        body: engine.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => const Center(
            child: Text('تعذر تحميل الكتالوج؛ أعد المحاولة أو راجع الصلاحيات.'),
          ),
          data: (CatalogEngineRepository repo) {
            _bootstrap(repo);
            return TabBarView(
              children: <Widget>[
                _productsTab(repo),
                _stockTab(repo),
                _numbersTab(repo),
              ],
            );
          },
        ),
      ),
    );
  }

  void _bootstrap(CatalogEngineRepository repo) {
    if (_bootstrapped) return;
    _bootstrapped = true;
    final String? selected = ref.read(selectedCompanyProvider);
    _companyId = selected;
    _companyId =
        _companyId ??
        (repo.companies().isEmpty
            ? null
            : repo.companies().first['id'].toString());
    _warehouseId = null; // Include definitions awaiting warehouse linking.
  }

  List<Map<String, dynamic>> _companies(CatalogEngineRepository repo) =>
      repo.companies();

  List<String> _companyIds(CatalogEngineRepository repo) =>
      _companies(repo)
          .map((Map<String, dynamic> c) => c['id'].toString())
          .toList();

  String _name(Map<String, dynamic> row) =>
      (row['name_ar'] ?? row['name_en'] ?? row['id']).toString();

  List<Map<String, dynamic>> _warehouses(CatalogEngineRepository repo) =>
      repo.warehouses(companyId: _companyId);

  // ------------------------------------------------------------------ EDITOR
  Future<void> _openEditor(
    CatalogEngineRepository repo, {
    required List<CatalogEngineDraft> rows,
    required int index,
  }) async {
    final List<String> companies = _companyIds(repo);
    final String selectedCompany =
        _companyId ?? (companies.isEmpty ? '' : companies.first);
    final current = index < rows.length ? rows[index] : null;
    final String selectedWarehouse = current?.warehouseId ?? _warehouseId ?? '';
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) => _CatalogEditorDialog(
        repo: repo,
        rows: rows,
        startIndex: index,
        companyId: selectedCompany,
        warehouseId: selectedWarehouse,
      ),
    );
    if (mounted) {
      ref.invalidate(catalogEngineProvider);
      ref.invalidate(productsProvider);
    }
  }

  Widget _catalogThumb(BuildContext context, String? reference) {
    final Widget fallback = Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Icon(Icons.image_not_supported_outlined, size: 20),
    );
    if (reference == null || reference.isEmpty) return fallback;
    if (reference.startsWith('asset:')) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.asset(
          reference.substring(6),
          width: 64,
          height: 64,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => fallback,
        ),
      );
    }
    if (reference.startsWith('data:image')) {
      try {
        return ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.memory(
            base64Decode(reference.substring(reference.indexOf(',') + 1)),
            width: 64,
            height: 64,
            fit: BoxFit.cover,
          ),
        );
      } catch (_) {
        return fallback;
      }
    }
    return fallback;
  }

  // ------------------------------------------------------------------ TAB 1
  Widget _productsTab(CatalogEngineRepository repo) {
    final List<CatalogEngineDraft> rows = repo.products(
      companyId: _companyId,
      warehouseId: _warehouseId,
      query: _query,
    );
    return Column(
      children: <Widget>[
        _filters(repo),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: <Widget>[
              Expanded(
                child: FilledButton.icon(
                  onPressed: _companyId == null
                      ? null
                      : () => _openEditor(repo, rows: rows, index: rows.length),
                  icon: const Icon(Icons.add),
                  label: Text(
                    _companyId == null
                        ? 'اختر الشركة المالكة للصنف'
                        : 'إضافة منتج',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${rows.length} منتج',
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: rows.isEmpty
              ? Center(child: Text(context.strings.catalogFilterEmpty))
              : Scrollbar(
                  thumbVisibility: true,
                  interactive: true,
                  child: ListView.builder(
                    key: const PageStorageKey<String>('catalog_hub_scroll'),
                    itemCount: rows.length,
                    itemBuilder: (BuildContext context, int i) =>
                        _productCard(repo, rows, i),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _filters(CatalogEngineRepository repo) {
    final strings = context.strings;
    final List<Map<String, dynamic>> companies = _companies(repo);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: DropdownButtonFormField<String?>(
                  initialValue: _companyId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: strings.catalogFilterCompany,
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: <DropdownMenuItem<String?>>[
                    DropdownMenuItem<String?>(
                      value: null,
                      child: Text(strings.catalogFilterAllCompanies),
                    ),
                    for (final Map<String, dynamic> c in companies)
                      DropdownMenuItem<String?>(
                        value: c['id'].toString(),
                        child: Text(_name(c), overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (String? value) {
                    if (value != null) {
                      ref.read(selectedCompanyProvider.notifier).select(value);
                    }
                    setState(() {
                      _companyId = value;
                      _warehouseId = null;
                    });
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<String?>(
                  initialValue: _warehouseId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: strings.catalogFilterWarehouse,
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: <DropdownMenuItem<String?>>[
                    DropdownMenuItem(
                      value: null,
                      child: Text(strings.catalogFilterAllWarehouses),
                    ),
                    for (final Map<String, dynamic> w in _warehouses(repo))
                      DropdownMenuItem<String?>(
                        value: w['id'].toString(),
                        child: Text(_name(w), overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (String? value) =>
                      setState(() => _warehouseId = value),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: strings.searchStockVariant,
              border: const OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (String value) => setState(() => _query = value),
          ),
        ],
      ),
    );
  }

  Widget _productCard(
    CatalogEngineRepository repo,
    List<CatalogEngineDraft> rows,
    int index,
  ) {
    final CatalogEngineDraft p = rows[index];
    final CatalogPricing pricing = pricingFor(p);
    final int stock = p.id == null || _warehouseId == null || _companyId == null
        ? p.stockQty
        : repo.stock.availableQuantity(
            companyId: _companyId!,
            warehouseId: _warehouseId!,
            productId: p.id!,
          );
    // البيع مسموح بدون رصيد افتراضياً (نشر/عرض): الزر يبقى ظاهراً، ويُنبَّه
    // المستخدم عند نقص المخزون بدل تعطيل الإضافة إلى السلة.
    final bool canCart =
        p.id != null && _companyId != null && _warehouseId != null;
    return Semantics(
      button: true,
      label: '${p.nameAr} — ${pricing.effective.format()} — ${p.sku}',
      child: InkWell(
        onTap: () => context.push('/product/${p.sku}'),
        borderRadius: BorderRadius.circular(12),
        child: Card(
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _catalogThumb(
                  context,
                  p.images.isEmpty ? null : p.images.first.reference,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        p.nameAr,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        '${p.sku} · ${p.currency}${p.warehouseId == null ? ' · مسودة بانتظار الربط' : ''}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      Text(
                        'بيع ${pricing.effective.format()} · تكلفة ${p.cost.format()}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      Text(
                        'هامش ${pricing.marginLabel} · مخزون $stock',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                Column(
                  children: <Widget>[
                    IconButton(
                      tooltip: 'تعديل',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () =>
                          _openEditor(repo, rows: rows, index: index),
                    ),
                    IconButton(
                      tooltip: p.published
                          ? 'إيقاف هذا المنتج من المتجر'
                          : 'إظهار هذا المنتج في المتجر',
                      icon: Icon(
                        p.published
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        color: p.published
                            ? null
                            : Theme.of(context).disabledColor,
                      ),
                      onPressed: p.id == null
                          ? null
                          : () => _togglePublication(repo, p),
                    ),
                    IconButton(
                      tooltip: canCart
                          ? 'أضف إلى السلة'
                          : 'لا مخزون في هذا المستودع',
                      icon: Icon(
                        Icons.add_shopping_cart,
                        color: canCart ? null : Theme.of(context).disabledColor,
                      ),
                      onPressed: canCart ? () => _addToCart(p) : null,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _addToCart(CatalogEngineDraft p) async {
    if (ref.read(selectedCompanyProvider) != _companyId ||
        ref.read(selectedWarehouseProvider) != _warehouseId) {
      CartFeedbackNotice.show(
        context,
        'اختر الشركة والمستودع نفسيهما من المتجر أولاً، ثم أعد الإضافة.',
      );
      return;
    }
    try {
      await ref
          .read(commerceRepositoryProvider)
          .addToCart(
            variantId: p.id!,
            quantity: 1,
            companyId: _companyId!,
            warehouseId: _warehouseId!,
            productName: p.nameAr,
            imageUrl: p.images.isEmpty ? null : p.images.first.reference,
            priceMinor: p.salePrice,
            currency: p.currency,
          );
      ref.invalidate(cartProvider);
      if (!mounted) return;
      CartFeedbackNotice.show(context, 'أُضيف ${p.nameAr} إلى السلة');
    } catch (e) {
      if (!mounted) return;
      CartFeedbackNotice.show(
        context,
        'تعذرت الإضافة؛ راجع توفر المنتج والسلة.',
      );
    }
  }
}
