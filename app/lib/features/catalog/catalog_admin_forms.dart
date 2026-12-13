import '../search/search_field.dart';
import '../../core/theme/brand_components.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/localization/app_strings.dart';
import 'catalog_repository.dart';
import 'catalog_product_variants.dart';

class CatalogProductForm extends StatelessWidget {
  const CatalogProductForm({
    super.key,
    required this.formKey,
    required this.categories,
    required this.selectedCategoryId,
    required this.onCategoryChanged,
    required this.onRetryCategories,
    required this.slug,
    required this.nameAr,
    required this.nameEn,
    required this.description,
    required this.sku,
    required this.variants,
    required this.minorUnit,
    required this.onAddVariant,
    required this.onRemoveVariant,
    required this.currency,
    required this.busy,
    required this.editing,
    required this.onSubmit,
    required this.submitLabel,
  });
  final GlobalKey<FormState> formKey;
  final AsyncValue<List<CatalogCategory>> categories;
  final String? selectedCategoryId;
  final ValueChanged<String?> onCategoryChanged;
  final VoidCallback onRetryCategories;
  final TextEditingController slug, nameAr, nameEn, description, sku;
  final List<CatalogVariantDraft> variants;
  final int minorUnit;
  final VoidCallback onAddVariant;
  final ValueChanged<int> onRemoveVariant;
  final String currency;
  final bool busy;
  final bool editing;
  final VoidCallback? onSubmit;
  final String submitLabel;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    return Form(
      key: formKey,
      child: ResponsiveFormGrid(
        children: [
          categories.when(
            loading: () => const LinearProgressIndicator(),
            error: (error, _) => Row(
              children: [
                Expanded(child: Text(s.networkError)),
                TextButton(onPressed: onRetryCategories, child: Text(s.retry)),
              ],
            ),
            data: (items) => DropdownButtonFormField<String>(
              key: ValueKey('$selectedCategoryId:${items.length}'),
              autovalidateMode: AutovalidateMode.onUserInteraction,
              initialValue: items.any((item) => item.id == selectedCategoryId)
                  ? selectedCategoryId
                  : null,
              decoration: InputDecoration(
                labelText: s.category,
                helperText: items.isEmpty ? s.selectCategory : null,
              ),
              items: items
                  .map(
                    (item) => DropdownMenuItem(
                      value: item.id,
                      child: Text(item.nameFor(s.isArabic)),
                    ),
                  )
                  .toList(),
              onChanged: onCategoryChanged,
              validator: (value) =>
                  value == null || !items.any((item) => item.id == value)
                  ? s.selectCategory
                  : null,
            ),
          ),
          const SizedBox(height: 10),
          Column(
            children: [
              _field(
                context,
                slug,
                s.slug,
                pattern: RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$'),
                helperText: s.slugHelper,
              ),
              _field(context, nameAr, s.nameArabic, minLength: 2),
              _field(context, nameEn, s.nameEnglish, optional: true),
              _field(
                context,
                description,
                s.description,
                optional: true,
                maxLength: 4000,
              ),
              _field(
                context,
                sku,
                s.sku,
                pattern: RegExp(r'^[A-Za-z0-9._-]{1,80}$'),
              ),
              if (!editing)
                CatalogVariantsEditor(
                  variants: variants,
                  currency: currency,
                  minorUnit: minorUnit,
                  onAdd: onAddVariant,
                  onRemove: onRemoveVariant,
                ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: busy ? null : onSubmit,
                  icon: busy
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save_outlined),
                  label: Text(submitLabel),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _field(
    BuildContext context,
    TextEditingController controller,
    String label, {
    RegExp? pattern,
    int minLength = 1,
    int? maxLength,
    bool optional = false,
    TextInputType? keyboard,
    String? validationMessage,
    String? helperText,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: [nameAr, nameEn, sku].contains(controller)
        ? SearchField(
            topic: 'products',
            label: label,
            controller: controller,
            valueOf: (hit) =>
                hit.values[controller == sku
                    ? 'sku'
                    : controller == nameEn
                    ? 'name_en'
                    : 'name_ar'] ??
                hit.title,
            validator: (value) {
              final input = value?.trim() ?? '';
              if (optional && input.isEmpty) return null;
              if (input.length < minLength ||
                  (pattern != null && !pattern.hasMatch(input))) {
                return validationMessage ?? context.strings.invalidField;
              }
              return null;
            },
          )
        : TextFormField(
            controller: controller,
            keyboardType: keyboard,
            maxLength: maxLength,
            decoration: InputDecoration(
              labelText: label,
              helperText: helperText,
            ),
            validator: (value) {
              final input = value?.trim() ?? '';
              if (optional && input.isEmpty) return null;
              if (input.length < minLength ||
                  (pattern != null && !pattern.hasMatch(input))) {
                return validationMessage ?? context.strings.invalidField;
              }
              return null;
            },
          ),
  );
}
