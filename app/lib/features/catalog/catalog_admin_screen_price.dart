part of 'catalog_admin_screen.dart';

extension _CatalogAdminScreenPriceActions on _CatalogAdminScreenState {
  Future<void> _createProduct(String companyId) async {
    if (_busy || _attempt.blocked || _form.currentState?.validate() != true) {
      return;
    }
    final minorUnit = catalogMinorUnitFor(ref, companyId);
    if (minorUnit == null) {
      _showApiError(null, context.strings.functionalCurrencyRequired);
      return;
    }
    final variantsPayload = catalogVariantsPayload(_variants, minorUnit);
    if (variantsPayload == null || _categoryId == null) {
      _showApiError(null, context.strings.invalidAmount);
      return;
    }
    final repository = ref.read(catalogAdminRepositoryProvider);
    final result = await _run(
      () => repository.createProduct(companyId, {
        'categoryId': _categoryId,
        'slug': _slug.text.trim(),
        'sku': _sku.text.trim(),
        'nameAr': _nameAr.text.trim(),
        if (_nameEn.text.trim().isNotEmpty) 'nameEn': _nameEn.text.trim(),
        if (_description.text.trim().isNotEmpty)
          'descriptionAr': _description.text.trim(),
        'variants': variantsPayload,
      }),
      context.strings.draftSaved,
    );
    if (result == null || !mounted || !(_editorCurrent?.call() ?? false)) {
      return;
    }
    final variants = result['variants'] as List? ?? const [];
    final variant = variants.whereType<Map>().firstOrNull;
    if (!mounted) return;
    _setScreenState(() {
      _draft = {
        'id': result['id'],
        'variantId': variant?['id'],
        'status': 'draft',
      };
      _listRefresh++;
    });
    _guard.markClean();
  }

  Future<void> _setPrice(String companyId) async {
    final variantId = _draft?['variantId']?.toString();
    if (_busy || _attempt.blocked || variantId == null) return;
    final currency =
        ref
            .read(companiesProvider)
            .asData
            ?.value
            .where((item) => item.id == companyId)
            .firstOrNull
            ?.currency ??
        '';
    if (currency.trim().isEmpty ||
        catalogMinorUnitFor(ref, companyId) == null) {
      _showApiError(null, context.strings.functionalCurrencyRequired);
      return;
    }
    final pinned = pinMetadataContext(ref, companyId);
    final repository = ref.read(catalogAdminRepositoryProvider);
    final unit = catalogMinorUnitFor(ref, companyId)!;
    bool same() =>
        mounted &&
        pinned() &&
        (_editorCurrent?.call() ?? false) &&
        identical(repository, ref.read(catalogAdminRepositoryProvider));
    if (!same()) return;
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => CatalogPriceDialog(
        initial: _price.text,
        currency: currency,
        minorUnit: unit,
        isCurrent: same,
        onPrice: (amount) async {
          if (!same()) return false;
          final result = await _run(
            () => repository.setPrice(companyId, variantId, amount),
            context.strings.save,
          );
          return result != null && same();
        },
      ),
    );
    if (saved == true && same()) _setScreenState(() => _listRefresh++);
  }
}
