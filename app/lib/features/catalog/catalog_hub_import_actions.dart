part of 'catalog_hub_screen.dart';

// ignore_for_file: invalid_use_of_protected_member

extension _CatalogHubImportActions on _CatalogHubScreenState {
  Future<void> _togglePublication(
    CatalogEngineRepository repo,
    CatalogEngineDraft product,
  ) async {
    try {
      final saved = await ref
          .read(catalogWriteRepositoryProvider)
          .setPublished(repo, product.id!, !product.published);
      if (!mounted) return;
      if (!saved) throw StateError('publication_not_saved');
      setState(() {});
      ref.invalidate(productsProvider);
      showAutoSnack(context, product.published
                ? 'أُوقف عرض المنتج في المتجر.'
                : 'حُفظ طلب نشر المنتج؛ راجع ظهوره في المتجر.',);
    } catch (_) {
      if (mounted) {
        showAutoSnack(context, 'تعذر تغيير النشر؛ اربط المستودع واستكمل الصورة والسعر والصلاحيات.',);
      }
    }
  }

  /// استيراد/تصدير الكتالوج: كان موجوداً في الشاشة القديمة وحدها، فاختفى عند
  /// توحيد الشاشة. عاد هنا كإجراء في شريط العنوان لنفس محرك الكتالوج.
  Future<void> _openImportExport() async {
    final String companyId = _companyId ?? '';
    if (companyId.isEmpty) {
      showAutoSnack(context, 'اختر شركة أولاً');
      return;
    }
    final engine = ref.read(catalogEngineProvider).asData?.value;
    if (engine != null &&
        [
          true,
          1,
        ].contains(engine.store.get('company', companyId)?['local_only'])) {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => LocalCatalogImportDialog(
          company: companyId,
          repository: engine,
          onChanged: () {
            if (mounted) setState(() => _warehouseId = null);
          },
        ),
      );
      if (mounted) ref.invalidate(catalogEngineProvider);
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('استيراد وتصدير الكتالوج'),
        content: SizedBox(
          width: 540,
          child: SingleChildScrollView(
            child: CatalogImportExportPanel(
              companyId: companyId,
              repository: ref.read(catalogAdminRepositoryProvider),
              onChanged: () => setState(() {}),
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    );
  }
}
