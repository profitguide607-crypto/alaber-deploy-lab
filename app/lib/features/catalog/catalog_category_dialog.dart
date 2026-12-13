import 'package:flutter/material.dart';

import '../../core/localization/app_strings.dart';
import '../../core/widgets/awaited_metadata_dialog.dart';

/// A category is metadata, not a stock/price/posting command. Never close this
/// route on validation alone or dispose controllers during its exit animation.
Future<bool?> showCatalogCategoryDialog(
  BuildContext context, {
  required bool Function() isCurrent,
  required Future<void> Function(Map<String, dynamic>) onSave,
}) {
  final slug = TextEditingController();
  final ar = TextEditingController();
  final en = TextEditingController();
  final form = GlobalKey<FormState>();
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialog) => MetadataControllerScope(
      controllers: [slug, ar, en],
      child: AwaitedMetadataDialog(
        title: dialog.strings.createCategory,
        formKey: form,
        isCurrent: isCurrent,
        onSave: onSave,
        saveLabel: dialog.strings.save,
        prepare: () => {
          'slug': slug.text.trim(),
          'nameAr': ar.text.trim(),
          if (en.text.trim().isNotEmpty) 'nameEn': en.text.trim(),
        },
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _field(
              dialog,
              slug,
              dialog.strings.slug,
              pattern: RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$'),
              helper: dialog.strings.slugHelper,
            ),
            _field(dialog, ar, dialog.strings.nameArabic),
            _field(dialog, en, dialog.strings.nameEnglish, optional: true),
          ],
        ),
      ),
    ),
  );
}

Widget _field(
  BuildContext context,
  TextEditingController controller,
  String label, {
  RegExp? pattern,
  bool optional = false,
  String? helper,
}) => Padding(
  padding: const EdgeInsets.only(bottom: 8),
  child: TextFormField(
    controller: controller,
    maxLength: pattern == null ? 120 : 80,
    decoration: InputDecoration(labelText: label, helperText: helper),
    validator: (value) {
      final text = value?.trim() ?? '';
      if (optional && text.isEmpty) return null;
      if (text.length < (pattern == null ? 2 : 1) ||
          text.length > (pattern == null ? 120 : 80) ||
          (pattern != null && !pattern.hasMatch(text))) {
        return context.strings.invalidField;
      }
      return null;
    },
  ),
);
