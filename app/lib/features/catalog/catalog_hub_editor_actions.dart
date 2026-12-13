part of 'catalog_hub_screen.dart';

// ignore_for_file: invalid_use_of_protected_member

final catalogEngineProvider = FutureProvider<CatalogEngineRepository>((
  ref,
) async {
  ref.watch(sessionProvider);
  final database = await ref.watch(localDatabaseProvider.future);
  final store = LocalEntityStore(database);
  return CatalogEngineRepository(
    store,
    canReadAccounting: (company) {
      if (!ref.mounted ||
          database.isClosed ||
          database.isMaintenanceActive ||
          !identical(ref.read(localDatabaseProvider).asData?.value, database)) {
        return false;
      }
      final actor = ref.read(sessionProvider).asData?.value;
      if (actor == null || actor.isGuest) return false;
      final row = store.get('session_user', actor.id);
      if (row == null) return false;
      final live = SessionUser.fromJson(row);
      return live.isActive &&
          !live.mustChangePassword &&
          live.hasPermissionFor(company, 'accounting:read');
    },
    canReadCompany: (company) {
      if (!ref.mounted ||
          database.isClosed ||
          database.isMaintenanceActive ||
          !identical(ref.read(localDatabaseProvider).asData?.value, database)) {
        return false;
      }
      final actor = ref.read(sessionProvider).asData?.value;
      if (actor == null || actor.isGuest) return false;
      final fresh = store.get('session_user', actor.id);
      return fresh != null &&
          catalogCompanyReadable(SessionUser.fromJson(fresh), company);
    },
  );
});

extension _CatalogEditorActions on _CatalogEditorDialogState {
  List<TextEditingController> get _controllers => [
    _name,
    _sku,
    _desc,
    _brand,
    _attributes,
    _video,
    _cost,
    _sale,
    _discount,
    _stock,
    _stockReason,
  ];

  String _snapshot() => jsonEncode([
    for (final c in _controllers) c.text,
    _currency,
    for (final image in _images)
      [image.id, image.reference, image.position, image.isPrimary],
  ]);

  void _edited() {
    if (!_loadingFields && !_saving) _feedback.edit(_snapshot());
  }

  void _feedbackChanged() {
    if (!mounted) return;
    if (_feedback.dirty) {
      _guard.markDirty();
    } else {
      _guard.markClean();
    }
    setState(() {});
  }

  Future<void> _close() async {
    if (_saving || !await _guard.confirmIfNeeded(context) || !mounted) return;
    if (!_saving) Navigator.of(context).pop();
  }

  Future<void> _move(int delta) async {
    if (_saving || !await _guard.confirmIfNeeded(context) || !mounted) return;
    if (_saving) return;
    final int next = _index + delta;
    if (next < 0 || next > _rows.length) return;
    _loadingFields = true;
    setState(() {
      _index = next;
      final CatalogEngineDraft? p = _current;
      _name.text = p?.nameAr ?? '';
      _sku.text = p?.sku ?? '';
      _desc.text = p?.description ?? '';
      _brand.text = p?.brandName ?? '';
      _attributes.text =
          (p?.attributes.entries ?? const <MapEntry<String, String>>[])
              .map((e) => '${e.key}=${e.value}')
              .join('\n');
      _video.text = p?.videoUrl ?? '';
      _cost.text = p == null ? '' : '${p.costPrice}';
      _sale.text = p == null ? '' : '${p.salePrice}';
      _discount.text = p == null ? '' : '${p.discountBp ~/ 100}';
      _observedQuantity = _quantity(p);
      _stock.text = p == null ? '' : '$_observedQuantity';
      _stockOperation = null;
      _stockReason.clear();
      _currency = p?.currency ?? 'YER';
      _images = List<CatalogEngineImage>.from(
        p?.images ?? const <CatalogEngineImage>[],
      );
      _message = '';
      _percent = 0;
    });
    _loadingFields = false;
    _feedback.load(_snapshot(), newRecord: _isNew);
  }

  Future<void> _pickImage() async {
    final index = _index;
    final snapshot = _snapshot();
    final picked = await pickCatalogImages();
    if (!mounted ||
        picked.isEmpty ||
        _saving ||
        index != _index ||
        snapshot != _snapshot()) {
      return;
    }
    setState(() {
      for (final file in picked.take(10 - _images.length)) {
        _images.add(
          CatalogEngineImage(
            id: 'img-${DateTime.now().microsecondsSinceEpoch}-${_images.length}',
            reference: file.reference,
            position: _images.length,
            isPrimary: _images.isEmpty,
          ),
        );
      }
      _edited();
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    late final CatalogEngineDraft draft;
    try {
      draft = _build();
    } on FormatException catch (error) {
      setState(() => _message = error.message);
      return;
    }
    if (!_feedback.begin()) return;
    setState(() {
      _saving = true;
      _percent = engineCompleteness(draft);
      _message = 'جارٍ الحفظ…';
    });
    late final CatalogSaveResult result;
    _stockOperation ??= 'count-${DateTime.now().microsecondsSinceEpoch}';
    try {
      result = await ref
          .read(catalogWriteRepositoryProvider)
          .save(
            widget.repo,
            draft,
            expectedQuantity: _observedQuantity,
            operationId: _stockOperation!,
            reason: _stockReason.text,
          );
      if (!mounted) return;
    } catch (_) {
      if (mounted) {
        _feedback.fail();
        setState(() {
          _saving = false;
          _message = 'لم يعتمد الحفظ. راجع الشركة النشطة والصلاحيات وحساب تسوية الجرد ومطابقة الرصيد. الكمية الموروثة بلا افتتاح موثق لا تتحول إلى حركة تلقائية.';
        });
      }
      return;
    }
    setState(() {
      _saving = false;
      _percent = result.percent;
      _message = result.message;
    });
    if (result.persisted) {
      _loadingFields = true;
      _observedQuantity = draft.stockQty;
      _stockOperation = null;
      _stockReason.clear();
      final List<CatalogEngineDraft> fresh = widget.repo.products(
        companyId: widget.companyId,
        warehouseId: widget.warehouseId,
      );
      _rows = List.of(fresh);
      setState(() {
        _index = fresh.indexWhere(
          (CatalogEngineDraft p) => p.id == result.productId,
        );
        if (_index < 0) _index = fresh.length;
        _message = '${result.message} · ${fresh.length} تعريف في نطاق العرض';
      });
      _loadingFields = false;
      _feedback.succeed(persistedSnapshot: _snapshot());
      showAutoSnack(context, result.message);
    } else {
      _feedback.fail();
    }
  }
}
