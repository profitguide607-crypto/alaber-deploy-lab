part of 'catalog_hub_screen.dart';

/// نافذة التحرير: تنقّل ‹ › بين المنتجات، سعر بيع + تكلفة + خصم + عملة،
/// وصور متعددة تُضاف فعلياً من الجهاز (تُحفظ كمرجع data URI).
class _CatalogEditorDialog extends ConsumerStatefulWidget {
  const _CatalogEditorDialog({
    required this.repo,
    required this.rows,
    required this.startIndex,
    required this.companyId,
    required this.warehouseId,
  });

  final CatalogEngineRepository repo;
  final List<CatalogEngineDraft> rows;
  final int startIndex;
  final String companyId;
  final String warehouseId;

  @override
  ConsumerState<_CatalogEditorDialog> createState() =>
      _CatalogEditorDialogState();
}

class _CatalogEditorDialogState extends ConsumerState<_CatalogEditorDialog> {
  late List<CatalogEngineDraft> _rows = List.of(widget.rows);
  late int _index = widget.startIndex;
  late final TextEditingController _name;
  late final TextEditingController _sku;
  late final TextEditingController _desc;
  late final TextEditingController _brand;
  late final TextEditingController _attributes;
  late final TextEditingController _video;
  late final TextEditingController _cost;
  late final TextEditingController _sale;
  late final TextEditingController _discount;
  late final TextEditingController _stock;
  String _currency = 'YER';
  List<CatalogEngineImage> _images = <CatalogEngineImage>[];
  String _message = '';
  int _percent = 0;
  bool _saving = false;
  bool _loadingFields = false;
  final _feedback = SaveFeedbackController();
  final _guard = UnsavedChangesController();
  final _stockReason = TextEditingController();
  String? _stockOperation;
  int _observedQuantity = 0;
  int _quantity(CatalogEngineDraft? product) =>
      product?.id == null ||
          product?.warehouseId == null ||
          product!.warehouseId!.isEmpty
      ? 0
      : widget.repo.stock.availableQuantity(
          companyId: product.companyId!,
          warehouseId: product.warehouseId!,
          productId: product.id!,
        );

  bool get _isNew => _index >= _rows.length;

  CatalogEngineDraft? get _current => _isNew ? null : _rows[_index];

  @override
  void initState() {
    super.initState();
    final CatalogEngineDraft? p = _current;
    _name = TextEditingController(text: p?.nameAr ?? '');
    _sku = TextEditingController(text: p?.sku ?? '');
    _desc = TextEditingController(text: p?.description ?? '');
    _brand = TextEditingController(text: p?.brandName ?? '');
    _attributes = TextEditingController(
      text: (p?.attributes.entries ?? const <MapEntry<String, String>>[])
          .map((e) => '${e.key}=${e.value}')
          .join('\n'),
    );
    _video = TextEditingController(text: p?.videoUrl ?? '');
    _cost = TextEditingController(text: p == null ? '' : '${p.costPrice}');
    _sale = TextEditingController(text: p == null ? '' : '${p.salePrice}');
    _discount = TextEditingController(
      text: p == null ? '' : '${p.discountBp ~/ 100}',
    );
    _observedQuantity = _quantity(p);
    _stock = TextEditingController(text: p == null ? '' : '$_observedQuantity');
    _currency = p?.currency ?? 'YER';
    _images = List<CatalogEngineImage>.from(
      p?.images ?? const <CatalogEngineImage>[],
    );
    _feedback.load(_snapshot(), newRecord: _isNew);
    _feedback.addListener(_feedbackChanged);
    for (final controller in _controllers) {
      controller.addListener(_edited);
    }
    if (_feedback.dirty) _guard.markDirty();
  }

  @override
  void dispose() {
    _feedback.removeListener(_feedbackChanged);
    _feedback.dispose();
    _guard.dispose();
    for (final controller in _controllers) {
      controller.removeListener(_edited);
    }
    _name.dispose();
    _sku.dispose();
    _desc.dispose();
    _brand.dispose();
    _attributes.dispose();
    _video.dispose();
    _cost.dispose();
    _sale.dispose();
    _discount.dispose();
    _stock.dispose();
    _stockReason.dispose();
    super.dispose();
  }

  int _inputInteger(String input) {
    final raw = input.trim();
    if (raw.isEmpty) return 0;
    final value = RegExp(r'^\d+$').hasMatch(raw) ? BigInt.tryParse(raw) : null;
    if (value == null || value > BigInt.from(9007199254740991)) {
      throw const FormatException(
        'أدخل عدداً صحيحاً صالحاً ضمن النطاق الآمن؛ لم يُحوّل الإدخال الخاطئ إلى صفر.',
      );
    }
    return value.toInt();
  }

  CatalogEngineDraft _build() => CatalogEngineDraft(
    id: _current?.id,
    sku: _sku.text.trim(),
    nameAr: _name.text.trim(),
    nameEn: _current?.nameEn ?? _name.text.trim(),
    description: _desc.text.trim(),
    videoUrl: _video.text.trim(),
    attributes: _parseAttributes(),
    brandName: _brand.text.trim(),
    companyId: widget.companyId.isEmpty ? null : widget.companyId,
    warehouseId: widget.warehouseId.isEmpty ? null : widget.warehouseId,
    categoryId: _current?.categoryId,
    currency: _currency,
    costPrice: _inputInteger(_cost.text),
    salePrice: _inputInteger(_sale.text),
    discountBp: _inputInteger(_discount.text) * 100,
    stockQty: _inputInteger(_stock.text),
    images: _images,
    published: (_current?.published ?? true) && widget.warehouseId.isNotEmpty,
  );

  CatalogEngineDraft _buildForPreview() {
    try {
      return _build();
    } on FormatException {
      return CatalogEngineDraft(
        sku: _sku.text.trim(),
        nameAr: _name.text.trim(),
        nameEn: _name.text.trim(),
      );
    }
  }

  Map<String, String> _parseAttributes() {
    final out = <String, String>{};
    for (final line
        in _attributes.text.split('\n').where((v) => v.trim().isNotEmpty)) {
      final index = line.indexOf('=');
      if (index < 1 || line.substring(index + 1).trim().isEmpty) {
        throw const FormatException('أدخل كل خاصية بصيغة الاسم=القيمة');
      }
      final key = line.substring(0, index).trim();
      if (out.containsKey(key)) throw const FormatException('اسم الخاصية مكرر');
      out[key] = line.substring(index + 1).trim();
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final draft = _buildForPreview();
    final List<CatalogIssue> issues = validateEngineDraft(draft);
    return PopScope<Object?>(
      canPop: !_saving && !_feedback.dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) _close();
      },
      child: AlertDialog(
        title: Row(
          children: <Widget>[
            IconButton(
              tooltip: strings.previousProduct,
              icon: const Icon(Icons.chevron_right),
              onPressed: _saving || _index == 0 ? null : () => _move(-1),
            ),
            Expanded(
              child: Text(
                _isNew ? strings.newProduct : strings.editProduct(_current?.nameAr ?? ''),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 15),
              ),
            ),
            IconButton(
              tooltip: strings.nextProduct,
              icon: const Icon(Icons.chevron_left),
              onPressed: _saving || _index >= _rows.length
                  ? null
                  : () => _move(1),
            ),
          ],
        ),
        content: AbsorbPointer(
          absorbing: _saving,
          child: ResponsiveDialogBody(
            child: ResponsiveFormGrid(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '${_index + 1} / ${_rows.length + 1}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                SearchField(
                  topic: 'products',
                  label: strings.productName,
                  controller: _name,
                ),
                SearchField(
                  topic: 'products',
                  label: strings.itemCodeSku,
                  controller: _sku,
                  valueOf: (hit) => hit.values['sku'] ?? hit.title,
                ),
                TextField(
                  controller: _brand,
                  decoration: InputDecoration(
                    labelText: strings.brand,
                  ),
                ),
                TextField(
                  controller: _attributes,
                  maxLines: 3,
                  decoration: InputDecoration(
                    labelText: strings.attributesAndDimensions,
                    hintText: strings.attributesHint,
                  ),
                ),
                TextField(
                  controller: _desc,
                  maxLines: 3,
                  decoration: InputDecoration(labelText: strings.descriptionLabel),
                ),
                ResponsiveFormFullWidth(
                  child: ResponsiveFormGrid(
                    children: [
                      TextField(
                        controller: _sale,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: strings.salePrice,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                      TextField(
                        controller: _cost,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: strings.costPrice,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                      DropdownButtonFormField<String>(
                        initialValue: _currency,
                        isExpanded: true,
                        decoration: InputDecoration(labelText: strings.currency),
                        items: <DropdownMenuItem<String>>[
                          for (final String code in CatalogMoney2.decimals.keys)
                            DropdownMenuItem<String>(
                              value: code,
                              child: Text(code),
                            ),
                        ],
                        onChanged: (String? v) => setState(() {
                          _currency = v ?? 'YER';
                          _edited();
                        }),
                      ),
                    ],
                  ),
                ),
                ResponsiveFormFullWidth(
                  child: ResponsiveFormGrid(
                    children: [
                      TextField(
                        controller: _discount,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: strings.discountPercent),
                        onChanged: (_) => setState(() {}),
                      ),
                      TextField(
                        controller: _stock,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: strings.warehouseQuantity,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ],
                  ),
                ),
                TextField(
                  controller: _stockReason,
                  enabled: !_saving,
                  maxLength: 1000,
                  decoration: InputDecoration(
                    labelText: strings.stockAdjustmentReason,
                    hintText: strings.stockCountNote,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                Text(strings.stockValuationNotice),
                const SizedBox(height: 8),
                Text(
                  strings.marginSummary(pricingFor(draft).marginLabel, pricingFor(draft).effective.format()),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 10),
                CatalogProductMedia(
                  references: _images.map((i) => i.reference).toList(),
                  videoUrl: _video.text,
                  height: 170,
                  onDelete: (index) => setState(() {
                    _images.removeAt(index);
                    _edited();
                  }),
                  onPrimary: (index) => setState(() {
                    final cover = _images.removeAt(index);
                    _images.insert(0, cover);
                    _images = [
                      for (final pair in _images.indexed)
                        CatalogEngineImage(
                          id: pair.$2.id,
                          reference: pair.$2.reference,
                          position: pair.$1,
                          isPrimary: pair.$1 == 0,
                        ),
                    ];
                    _edited();
                  }),
                ),
                OutlinedButton.icon(
                  onPressed: _images.length >= 10 ? null : _pickImage,
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                  label: Text(strings.addImages),
                ),
                TextField(
                  controller: _video,
                  decoration: InputDecoration(
                    labelText: strings.productVideoUrl,
                    hintText: 'https://…',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 8),
                LinearProgressIndicator(value: _percent / 100),
                const SizedBox(height: 4),
                Text(
                  _message.isEmpty ? strings.progressPercent(_percent) : _message,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                for (final CatalogIssue issue in issues.take(3))
                  Text(
                    '• ${issue.message}',
                    style: TextStyle(
                      fontSize: 11,
                      color: issue.blocking
                          ? Theme.of(context).colorScheme.error
                          : Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: _saving ? null : _close,
            child: Text(strings.close),
          ),
          SaveFeedbackButton(controller: _feedback, onSave: _save),
        ],
      ),
    );
  }
}
