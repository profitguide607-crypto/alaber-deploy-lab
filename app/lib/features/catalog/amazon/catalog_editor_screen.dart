import '../../../core/widgets/header_tools.dart';

import 'package:flutter/material.dart';

import '../catalog_media.dart';
import '../catalog_money.dart';
import '../../company/company_categories_screen.dart';
import 'catalog_models.dart';
import 'package:app/core/widgets/status_snack.dart';

/// Standalone, distraction-free catalog editor (three steps:
/// identity → album → pricing/attributes). Separate from the admin shell so it
/// can be pushed full screen and reused on phones and tablets.
class CatalogEditorScreen extends StatefulWidget {
  const CatalogEditorScreen({
    super.key,
    this.initial,
    this.types = const <ProductTypeDef>[],
    this.onSubmit,
  });

  final CatalogDraft? initial;
  final List<ProductTypeDef> types;
  final void Function(CatalogDraft draft, List<ValidationIssue> issues)?
  onSubmit;

  @override
  State<CatalogEditorScreen> createState() => _CatalogEditorScreenState();
}

class _CatalogEditorScreenState extends State<CatalogEditorScreen> {
  late CatalogDraft _draft;
  late final TextEditingController _title;
  late final TextEditingController _sku;
  late final TextEditingController _price;
  late final TextEditingController _stock;
  late final TextEditingController _description;
  int _step = 0;

  @override
  void initState() {
    super.initState();
    _draft = widget.initial ?? CatalogDraft();
    _title = TextEditingController(text: _draft.title);
    _sku = TextEditingController(text: _draft.sku);
    // السعر يُكتب كما هو بعملة الشركة (15000 = خمسة عشر ألفاً) بلا ×100.
    _price = TextEditingController(
      text: _draft.priceMinor > 0 ? _draft.priceMinor.toString() : '',
    );
    _stock = TextEditingController(text: _draft.stockQty.toString());
    _description = TextEditingController(text: _draft.description);
  }

  @override
  void dispose() {
    _title.dispose();
    _sku.dispose();
    _price.dispose();
    _stock.dispose();
    _description.dispose();
    super.dispose();
  }

  ProductTypeDef? get _selectedType {
    for (final ProductTypeDef type in widget.types) {
      if (type.id == _draft.typeId) return type;
    }
    return null;
  }

  /// يفتح منتقي الصور الحقيقي، يقرأ البايتات، ويخزّنها كمرجع دائم داخل السجل
  /// المحلي — فتظهر في الكتالوج والمتجر وبعد إعادة التشغيل وبلا شبكة.
  Future<void> _pickImages({required bool fromCamera}) async {
    final int room = AlbumRules.maxImages - _draft.images.length;
    if (room <= 0) return;
    List<PickedCatalogImage> picked;
    try {
      picked = await pickCatalogImages(
        fromCamera: fromCamera,
        multiple: !fromCamera,
      );
    } catch (error) {
      if (mounted) {
        showAutoSnack(context, 'تعذّر فتح الصور: $error');
      }
      return;
    }
    if (picked.isEmpty || !mounted) return;
    var images = _draft.images;
    for (final PickedCatalogImage item in picked.take(room)) {
      images = AlbumRules.add(
        images,
        AlbumImageItem(
          id: 'img-${DateTime.now().microsecondsSinceEpoch}-${images.length}',
          storageKey: item.reference,
          altText: item.fileName,
        ),
      );
    }
    setState(() => _draft = _draft.copyWith(images: images));
  }

  void _sync() {
    _draft = _draft.copyWith(
      title: _title.text,
      sku: _sku.text,
      priceMinor: CatalogMoney.parse(_price.text, 'YER').amount,
      stockQty: int.tryParse(_stock.text.trim()) ?? 0,
      description: _description.text,
    );
  }

  List<ValidationIssue> get _issues =>
      CatalogRules.validate(_draft, type: _selectedType);

  void _submit() {
    _sync();
    final List<ValidationIssue> issues = _issues;
    if (widget.onSubmit != null) {
      widget.onSubmit!(_draft, issues);
      return;
    }
    showAutoSnack(context, issues.any((ValidationIssue i) => i.blocking)
              ? 'أكمل الحقول المطلوبة قبل الحفظ'
              : 'جاهز للحفظ (${CatalogRules.completeness(_draft, type: _selectedType)}%)',);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final List<ValidationIssue> issues = _issues;
    final int score = CatalogRules.completeness(_draft, type: _selectedType);

    return Scaffold(
      appBar: AppBar(
        title: const Text('محرر الكتالوج'),
        actions: <Widget>[
          const HeaderTools(),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 12),
            child: Center(
              child: SizedBox(
                width: 46,
                height: 46,
                child: Stack(
                  alignment: Alignment.center,
                  children: <Widget>[
                    CircularProgressIndicator(
                      value: score / 100,
                      strokeWidth: 4,
                      backgroundColor:
                          theme.colorScheme.surfaceContainerHighest,
                    ),
                    Text('$score%', style: theme.textTheme.labelSmall),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: <Widget>[
                for (int i = 0; i < 3; i++)
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _step = i),
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: _step == i
                              ? theme.colorScheme.primary
                              : theme.colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Center(
                          child: Text(
                            <String>[
                              'البيانات',
                              'الألبوم',
                              'السعر والخصائص',
                            ][i],
                            style: TextStyle(
                              fontSize: 12,
                              color: _step == i
                                  ? theme.colorScheme.onPrimary
                                  : theme.colorScheme.onSurface,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (issues.isNotEmpty)
            Container(
              width: double.infinity,
              color: theme.colorScheme.errorContainer.withValues(alpha: 0.45),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Text(
                issues.first.message,
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.onErrorContainer,
                ),
              ),
            ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: <Widget>[
                if (_step == 0) ...<Widget>[
                  TextField(
                    controller: _title,
                    decoration: const InputDecoration(
                      labelText: 'اسم المنتج *',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(_sync),
                  ),
                  const SizedBox(height: 14),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      'نوع المنتج *',
                      style: theme.textTheme.labelLarge,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: widget.types
                        .map(
                          (ProductTypeDef t) => ChoiceChip(
                            label: Text(t.name),
                            selected: _draft.typeId == t.id,
                            onSelected: (bool on) => setState(
                              () => _draft = _draft.copyWith(
                                typeId: on ? t.id : '',
                              ),
                            ),
                          ),
                        )
                        .toList(growable: false),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _sku,
                    decoration: const InputDecoration(
                      labelText: 'رمز المنتج (SKU)',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(_sync),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _description,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'الوصف',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(_sync),
                  ),
                ],
                if (_step == 1) ...<Widget>[
                  Text(
                    'صور المنتج (حتى ${AlbumRules.maxImages} صور)',
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 10),
                  if (_draft.images.isEmpty)
                    Container(
                      height: 110,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        border: Border.all(color: theme.dividerColor),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Text('أضف صورة الغلاف أولًا'),
                    ),
                  for (final AlbumImageItem image in _draft.images)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: SizedBox(
                          width: 44,
                          height: 44,
                          child: catalogImage(
                            image.storageKey,
                            width: 44,
                            height: 44,
                          ),
                        ),
                      ),
                      title: Text(
                        image.altText.isEmpty
                            ? image.storageKey
                            : image.altText,
                      ),
                      subtitle: Text(
                        image.isPrimary ? 'الغلاف' : 'صورة إضافية',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          IconButton(
                            tooltip: 'اجعلها الغلاف',
                            icon: const Icon(Icons.star_outline),
                            onPressed: () => setState(
                              () => _draft = _draft.copyWith(
                                images: AlbumRules.promoteCover(
                                  _draft.images,
                                  image.id,
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'حذف',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => setState(
                              () => _draft = _draft.copyWith(
                                images: AlbumRules.remove(
                                  _draft.images,
                                  image.id,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      FilledButton.tonalIcon(
                        onPressed: _draft.images.length >= AlbumRules.maxImages
                            ? null
                            : () => _pickImages(fromCamera: false),
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('اختيار صور من الجهاز'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: _draft.images.length >= AlbumRules.maxImages
                            ? null
                            : () => _pickImages(fromCamera: true),
                        icon: const Icon(Icons.photo_camera_outlined),
                        label: const Text('تصوير منتج'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const CompanyCategoriesScreen(),
                          ),
                        ),
                        icon: const Icon(Icons.category_outlined),
                        label: const Text('إدارة التصنيفات'),
                      ),
                    ],
                  ),
                ],
                if (_step == 2) ...<Widget>[
                  TextField(
                    controller: _price,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'السعر *',
                      border: OutlineInputBorder(),
                      suffixText: 'ر.ي',
                    ),
                    onChanged: (_) => setState(_sync),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _stock,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'الكمية في المخزون',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(_sync),
                  ),
                  const SizedBox(height: 18),
                  if (_selectedType != null &&
                      _selectedType!.attributes.isNotEmpty)
                    Text('خصائص النوع', style: theme.textTheme.titleSmall),
                  for (final AttributeDef a
                      in _selectedType?.attributes ?? const <AttributeDef>[])
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: TextFormField(
                        initialValue: _draft.attributes[a.code] ?? '',
                        decoration: InputDecoration(
                          labelText: '${a.label}${a.required ? ' *' : ''}',
                          border: const OutlineInputBorder(),
                        ),
                        onChanged: (String value) {
                          final Map<String, String> next =
                              Map<String, String>.from(_draft.attributes);
                          next[a.code] = value;
                          setState(
                            () => _draft = _draft.copyWith(attributes: next),
                          );
                        },
                      ),
                    ),
                ],
              ],
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Row(
                children: <Widget>[
                  if (_step > 0)
                    OutlinedButton(
                      onPressed: () => setState(() => _step -= 1),
                      child: const Text('السابق'),
                    ),
                  const Spacer(),
                  if (_step < 2)
                    FilledButton(
                      onPressed: () => setState(() => _step += 1),
                      child: const Text('التالي'),
                    )
                  else
                    FilledButton.icon(
                      onPressed: _submit,
                      icon: const Icon(Icons.save_outlined),
                      label: const Text('حفظ'),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
