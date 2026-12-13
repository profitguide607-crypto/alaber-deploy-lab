import 'package:flutter/material.dart';

import '../../core/widgets/image_reference_field.dart';
import 'catalog_models.dart';
import 'storefront_settings.dart';

class StorefrontCardEditor extends StatefulWidget {
  const StorefrontCardEditor({
    super.key,
    this.card,
    required this.categories,
    required this.allowLocal,
    required this.isCurrent,
  });
  final StorefrontCard? card;
  final List<CatalogCategory> categories;
  final bool allowLocal;
  final bool Function() isCurrent;
  @override
  State<StorefrontCardEditor> createState() => _StorefrontCardEditorState();
}

class _StorefrontCardEditorState extends State<StorefrontCardEditor> {
  final form = GlobalKey<FormState>();
  late final title = TextEditingController(text: widget.card?.title ?? '');
  late final subtitle = TextEditingController(
    text: widget.card?.subtitle ?? '',
  );
  late final image = TextEditingController(text: widget.card?.image ?? '');
  late String category =
      widget.categories.any((c) => c.id == widget.card?.categoryId)
      ? widget.card!.categoryId
      : '';
  String? error;
  @override
  void dispose() {
    title.dispose();
    subtitle.dispose();
    image.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.card == null ? 'بطاقة عرض جديدة' : 'تعديل بطاقة العرض'),
    content: SizedBox(
      width: 480,
      child: SingleChildScrollView(
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: title,
                maxLength: 120,
                decoration: const InputDecoration(labelText: 'عنوان البطاقة'),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'أدخل عنوانًا' : null,
              ),
              TextFormField(
                controller: subtitle,
                maxLength: 240,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'العبارة المرافقة',
                ),
              ),
              DropdownButtonFormField<String>(
                initialValue: category,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'نوع المنتجات المرتبط',
                ),
                items: [
                  const DropdownMenuItem(
                    value: '',
                    child: Text('بطاقة تعريفية دون انتقال'),
                  ),
                  for (final c in widget.categories)
                    DropdownMenuItem(
                      value: c.id,
                      child: Text(c.nameAr, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setState(() => category = v ?? ''),
              ),
              const SizedBox(height: 12),
              ImageReferenceField(
                controller: image,
                allowLocal: widget.allowLocal,
                label: 'صورة البطاقة',
              ),
              const Text(
                'صورة تملك الشركة حق استخدامها؛ لا تُضاف منتجات أو أسعار عند حفظ بطاقة العرض.',
              ),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('رجوع'),
      ),
      FilledButton(
        onPressed: () {
          if (!widget.isCurrent()) {
            setState(
              () => error = 'تغير سياق الشركة؛ أغلق البطاقة وأعد فتح الشاشة.',
            );
            return;
          }
          if (form.currentState?.validate() != true) return;
          try {
            final result = StorefrontCard(
              id:
                  widget.card?.id ??
                  'card-${DateTime.now().microsecondsSinceEpoch}',
              title: StorefrontSettings.text(title.text, 120),
              subtitle: StorefrontSettings.text(subtitle.text, 240),
              categoryId: category,
              image: StorefrontSettings.image(image.text, widget.allowLocal),
            );
            Navigator.pop(context, result);
          } catch (_) {
            setState(
              () => error = 'راجع النصوص ورابط الصورة وحجمها؛ لا تُقبل روابط خاصة أو مؤقتة.',
            );
          }
        },
        child: const Text('اعتماد البطاقة في المسودة'),
      ),
    ],
  );
}
