import '../../core/widgets/header_tools.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dio/dio.dart';

import '../../core/localization/app_strings.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/routing/unsaved_changes_guard.dart';
import '../../core/session/session_providers.dart';
import '../../core/database/local_database.dart';
import 'catalog_category_dialog.dart';
import '../../core/widgets/metadata_context.dart';
import 'catalog_admin_currency.dart';
import 'catalog_admin_repository.dart';
import 'catalog_admin_screen_view.dart';
import 'catalog_admin_strings.dart';
import 'catalog_repository.dart';
import 'catalog_product_variants.dart';
import 'catalog_command_attempt.dart';
import 'catalog_price_dialog.dart';
import 'package:app/core/widgets/status_snack.dart';
part 'catalog_admin_screen_price.dart';

class CatalogAdminScreen extends ConsumerStatefulWidget {
  const CatalogAdminScreen({super.key});
  @override
  ConsumerState<CatalogAdminScreen> createState() => _CatalogAdminScreenState();
}

class _CatalogAdminScreenState extends ConsumerState<CatalogAdminScreen> {
  final _form = GlobalKey<FormState>();
  final _slug = TextEditingController();
  final _nameAr = TextEditingController();
  final _nameEn = TextEditingController();
  final _description = TextEditingController();
  final _sku = TextEditingController();
  final _variantSku = TextEditingController();
  final _variantName = TextEditingController();
  final _price = TextEditingController();
  List<CatalogVariantDraft> _variants = [CatalogVariantDraft()];
  final _productSearch = TextEditingController();
  String? _categoryId;
  Map<String, dynamic>? _draft;
  String _searchQuery = '';
  int _listRefresh = 0;
  bool _busy = false;
  final _attempt = CatalogCommandAttempt();
  bool Function()? _editorCurrent;
  late final _guard = _CatalogUnsavedGuard(() => _busy);
  @override
  void initState() {
    super.initState();
    for (final controller in [
      _slug,
      _nameAr,
      _nameEn,
      _description,
      _sku,
      _variantSku,
      _variantName,
      _price,
    ]) {
      controller.addListener(_onEditorChanged);
    }
  }

  void _onEditorChanged() => _guard.markDirty();
  @override
  void dispose() {
    _attempt.dispose();
    for (final controller in [
      _slug,
      _nameAr,
      _nameEn,
      _description,
      _sku,
      _variantSku,
      _variantName,
      _price,
    ]) {
      controller.removeListener(_onEditorChanged);
    }
    _slug.dispose();
    _nameAr.dispose();
    _nameEn.dispose();
    _description.dispose();
    _sku.dispose();
    _variantSku.dispose();
    _variantName.dispose();
    _price.dispose();
    for (final variant in _variants) {
      variant.dispose();
    }
    _productSearch.dispose();
    _guard.dispose();
    super.dispose();
  }

  Future<void> _createCategory(String companyId) async {
    if (_busy || _attempt.blocked || !(_editorCurrent?.call() ?? false)) return;
    // Pin before opening the route, not when the user finally presses save.
    final current = pinMetadataContext(ref, companyId);
    final repository = ref.read(catalogAdminRepositoryProvider);
    bool same() =>
        current() &&
        identical(repository, ref.read(catalogAdminRepositoryProvider));
    if (!same()) return;
    setState(() => _busy = true);
    Map<String, dynamic>? acknowledged;
    try {
      final saved = await showCatalogCategoryDialog(
        context,
        isCurrent: same,
        onSave: (body) async {
          if (!same()) throw StateError('catalogue_category_context_changed');
          final result = await repository.createCategory(companyId, body);
          if (!same()) throw StateError('catalogue_category_context_changed');
          acknowledged = result;
        },
      );
      if (!mounted || !same() || saved != true || acknowledged == null) return;
      setState(() => _categoryId = acknowledged!['id'] as String);
      _guard.markDirty();
      ref.invalidate(categoriesProvider);
      _success(context.strings.save);
    } catch (error) {
      if (mounted && same()) _showApiError(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _selectProduct(Map<String, dynamic> product) {
    if (_busy ||
        _attempt.blocked ||
        !(_editorCurrent?.call() ?? false) ||
        product['local_pending'] == true) {
      return;
    }
    final amount = (product['amount_minor'] as num?)?.toInt();
    final currency = product['currency']?.toString();
    final digits =
        ref
            .read(currenciesProvider)
            .asData
            ?.value
            .where((unit) => unit.code == currency)
            .firstOrNull
            ?.minorUnit ??
        2;
    final scale = List<int>.filled(digits, 10).fold(1, (a, b) => a * b);
    setState(() {
      _draft = {
        'id': product['id'],
        'variantId': product['variant_id'],
        'status': product['status'],
      };
      _categoryId = product['category_id']?.toString();
      _slug.text = product['slug']?.toString() ?? '';
      _sku.text = product['sku']?.toString() ?? '';
      _nameAr.text = product['name_ar']?.toString() ?? '';
      _nameEn.text = product['name_en']?.toString() ?? '';
      _description.text = product['description_ar']?.toString() ?? '';
      _variantSku.text = product['variant_sku']?.toString() ?? '';
      _variantName.text = product['variant_name']?.toString() ?? '';
      _price.text = amount == null
          ? ''
          : digits == 0
          ? '$amount'
          : '${amount ~/ scale}.${(amount % scale).toString().padLeft(digits, '0')}';
    });
    _guard.markClean();
  }

  void _resetEditor() {
    if (_busy || _attempt.blocked) return;
    for (final variant in _variants) {
      variant.dispose();
    }
    setState(() {
      _draft = null;
      _categoryId = null;
      _variants = [CatalogVariantDraft()];
      for (final controller in [
        _slug,
        _nameAr,
        _nameEn,
        _description,
        _sku,
        _variantSku,
        _variantName,
        _price,
      ]) {
        controller.clear();
      }
    });
    _guard.markClean();
  }

  void _setScreenState(VoidCallback update) => setState(update);

  Future<void> _saveProduct(String companyId) async {
    if (_busy || _attempt.blocked) return;
    if (_draft == null) {
      await _createProduct(companyId);
      return;
    }
    if (_form.currentState?.validate() != true || _categoryId == null) return;
    final repository = ref.read(catalogAdminRepositoryProvider);
    final id = _draft!['id'] as String;
    final result = await _run(
      () => repository.updateProduct(companyId, id, {
        'categoryId': _categoryId,
        'sku': _sku.text.trim(),
        'slug': _slug.text.trim(),
        'nameAr': _nameAr.text.trim(),
        'nameEn': _nameEn.text.trim(),
        'descriptionAr': _description.text.trim(),
      }),
      context.strings.productUpdated,
    );
    if (result != null && mounted && (_editorCurrent?.call() ?? false)) {
      _guard.markClean();
      setState(() => _listRefresh++);
    }
  }

  Future<void> _publish(String companyId) async {
    final productId = _draft?['id']?.toString();
    if (_busy || _attempt.blocked || _guard.isDirty || productId == null) {
      return;
    }
    final published = await _run(
      () => ref
          .read(catalogAdminRepositoryProvider)
          .publish(companyId, productId),
      context.strings.publish,
    );
    if (published != null && mounted && (_editorCurrent?.call() ?? false)) {
      setState(() {
        _draft = {...?_draft, 'status': 'active'};
        _listRefresh++;
      });
      _guard.markClean();
    }
    if (mounted && (_editorCurrent?.call() ?? false)) {
      ref.invalidate(productsProvider);
    }
  }

  Future<Map<String, dynamic>?> _run(
    Future<Map<String, dynamic>> Function() action,
    String success,
  ) async {
    if (_busy || _attempt.blocked) return null;
    final company = ref.read(selectedCompanyProvider);
    if (company == null) return null;
    final repository = ref.read(catalogAdminRepositoryProvider);
    final pinned = pinMetadataContext(ref, company);
    bool same() =>
        mounted &&
        pinned() &&
        (_editorCurrent?.call() ?? false) &&
        identical(repository, ref.read(catalogAdminRepositoryProvider));
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _busy = true);
    try {
      final result = await _attempt.run(isCurrent: same, action: action);
      if (result != null && same()) _success(success);
      return result;
    } catch (_) {
      if (mounted) {
        _guard.markDirty();
        _showApiError(
          null,
          'لم يُتحقق من اكتمال الأمر؛ بقيت المدخلات. راجع السجل الأصلي قبل إعادة الإرسال لتجنب تكرار المنتج أو السعر أو النشر.',
        );
      }
      return null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _success(String message) {
    if (mounted) {
      showAutoSnack(context, message);
    }
  }

  void _showApiError(Object? error, [String? fallback]) {
    if (!mounted) return;
    final message =
        fallback ??
        (error is DioException && error.response?.statusCode == 403
            ? context.strings.permissionDenied
            : error is DioException && error.response?.statusCode == 409
            ? context.strings.operationConflict
            : context.strings.networkError);
    showAutoSnack(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(sessionProvider).asData?.value;
    final s = context.strings;
    if (user == null || !user.hasPermissionInAnyCompany('catalog:write')) {
      return Scaffold(
        appBar: AppBar(
          actions: const [HeaderTools()],
          title: Text(s.adminCatalog),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(s.catalogWriteRequired, textAlign: TextAlign.center),
          ),
        ),
      );
    }
    final databaseReady =
        ref.watch(localDatabaseProvider).asData?.value != null;
    ref.watch(networkSettingsProvider);
    ref.watch(dioProvider);
    ref.watch(catalogAdminRepositoryProvider);
    final companies = ref.watch(companiesProvider);
    final selectedCompanyId = ref.watch(selectedCompanyProvider);
    final companyId =
        selectedCompanyId != null &&
            user.hasPermissionFor(selectedCompanyId, 'catalog:write')
        ? selectedCompanyId
        : null;
    if (selectedCompanyId != null && companyId == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ref.read(selectedCompanyProvider) == selectedCompanyId) {
          ref.read(selectedCompanyProvider.notifier).select(null);
        }
      });
    }
    final categories = ref.watch(categoriesProvider);
    final company = companies.asData?.value
        .where((item) => item.id == companyId)
        .firstOrNull;
    final minorUnit =
        ref
            .watch(currenciesProvider)
            .asData
            ?.value
            .where((unit) => unit.code == company?.currency)
            .firstOrNull
            ?.minorUnit ??
        2;
    final canCreate =
        companyId != null &&
        _categoryId != null &&
        categories.asData?.value.isNotEmpty == true;
    if (companyId != null && databaseReady && _editorCurrent == null) {
      _editorCurrent = pinMetadataContext(ref, companyId);
    }
    final stale =
        !databaseReady || (_editorCurrent != null && !_editorCurrent!());
    return PopScope<Object?>(
      canPop: !_busy,
      child: CatalogAdminScreenView(
        user: user,
        companies: companies,
        categories: categories,
        companyId: companyId,
        companyCurrency: company?.currency ?? '',
        minorUnit: minorUnit,
        draft: _draft,
        busy: _busy || _attempt.reviewRequired || stale,
        commandNotice: _attempt.reviewRequired
            ? 'نتيجة الأمر تحتاج مراجعة السجل الأصلي؛ لم يُفعّل إرسال بديل. المدخلات محفوظة في هذه الشاشة.'
            : stale
            ? 'تغير سياق الجلسة أو الشركة أو القاعدة؛ لا يمكن إرسال هذه المدخلات من السياق الجديد.'
            : null,
        searchQuery: _searchQuery,
        listRefresh: _listRefresh,
        form: _form,
        slug: _slug,
        nameAr: _nameAr,
        nameEn: _nameEn,
        description: _description,
        sku: _sku,
        productSearch: _productSearch,
        variants: _variants,
        categoryId: _categoryId,
        guard: _guard,
        repository: ref.read(catalogAdminRepositoryProvider),
        onCompanyChanged: (value) {
          if (_busy ||
              _attempt.blocked ||
              value == null ||
              !user.hasPermissionFor(value, 'catalog:write')) {
            return;
          }
          _resetEditor();
          _editorCurrent = null;
          ref.read(selectedCompanyProvider.notifier).select(value);
        },
        onRetryCompanies: () => ref.invalidate(companiesProvider),
        onSearchChanged: (value) => setState(() {
          _searchQuery = value.trim();
          _listRefresh++;
        }),
        onImportExportChanged: () => setState(() => _listRefresh++),
        onImportBusyChanged: (value) {
          if (mounted) setState(() => _busy = value);
        },
        onSelectProduct: _selectProduct,
        onCreateCategory: companyId == null || _busy
            ? null
            : () => _createCategory(companyId),
        onResetEditor: _busy ? null : _resetEditor,
        onCategoryChanged: (value) {
          _guard.markDirty();
          setState(() => _categoryId = value);
        },
        onRetryCategories: () => ref.invalidate(categoriesProvider),
        onAddVariant: () {
          _guard.markDirty();
          setState(() => _variants.add(CatalogVariantDraft()));
        },
        onRemoveVariant: (index) => setState(() {
          if (_variants.length <= 1) return;
          _guard.markDirty();
          _variants.removeAt(index).dispose();
        }),
        onSubmit: canCreate ? () => _saveProduct(companyId) : null,
        onSetPrice: companyId == null || _draft?['variantId'] == null
            ? null
            : () => _setPrice(companyId),
        onPublish:
            companyId == null || _guard.isDirty || _draft?['status'] != 'draft'
            ? null
            : () => _publish(companyId),
      ),
    );
  }
}

/// Shell navigation asks the same route guard; an in-flight command cannot be
/// discarded by confirming the ordinary dirty-form leave dialog.
class _CatalogUnsavedGuard extends UnsavedChangesController {
  _CatalogUnsavedGuard(this.busy);
  final bool Function() busy;
  @override
  Future<bool> confirmIfNeeded(BuildContext context) =>
      busy() ? Future.value(false) : super.confirmIfNeeded(context);
}
