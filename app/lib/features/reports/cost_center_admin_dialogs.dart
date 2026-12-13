import 'package:flutter/material.dart';

import '../../core/localization/app_strings.dart';
import '../../core/widgets/awaited_metadata_dialog.dart';

Future<bool?> showCostCenterDialog(
  BuildContext context,
  List<Map<String, dynamic>> parents, {
  required bool Function() isCurrent,
  required Future<void> Function(Map<String, dynamic>) onSave,
  VoidCallback? onFailure,
}) async {
  final code = TextEditingController();
  final ar = TextEditingController();
  final en = TextEditingController();
  final form = GlobalKey<FormState>();
  var type = 'branch';
  String? parentId;
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialog) => MetadataControllerScope(
      controllers: [code, ar, en],
      child: StatefulBuilder(
        builder: (dialog, setState) => AwaitedMetadataDialog(
          title: context.strings.createCostCenter,
          formKey: form,
          isCurrent: isCurrent,
          onSave: onSave,
          onFailure: onFailure,
          saveLabel: context.strings.save,
          prepare: () => {
            'code': code.text.trim(),
            'nameAr': ar.text.trim(),
            'nameEn': en.text.trim(),
            'centerType': type,
            'parentId': ?parentId,
          },
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: code,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  labelText: context.strings.centerCode,
                ),
                validator: (value) =>
                    RegExp(r'^[A-Z0-9_-]{2,32}$').hasMatch(value?.trim() ?? '')
                    ? null
                    : context.strings.invalidValue,
              ),
              TextFormField(
                controller: ar,
                decoration: InputDecoration(
                  labelText: context.strings.nameArabic,
                ),
                validator: _required,
              ),
              TextFormField(
                controller: en,
                decoration: InputDecoration(
                  labelText: context.strings.nameEnglish,
                ),
                validator: _required,
              ),
              DropdownButtonFormField<String>(
                initialValue: type,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: context.strings.costCenterType,
                ),
                items: [
                  for (final value in [
                    'branch',
                    'department',
                    'project',
                    'other',
                  ])
                    DropdownMenuItem(
                      value: value,
                      child: Text(
                        _typeName(context.strings, value),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (value) => setState(() => type = value ?? 'branch'),
              ),
              DropdownButtonFormField<String?>(
                initialValue: parentId,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: context.strings.parentCostCenter,
                ),
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(context.strings.noParent),
                  ),
                  for (final parent in parents.where(
                    (row) => row['is_active'] == 1 || row['is_active'] == true,
                  ))
                    DropdownMenuItem<String?>(
                      value: parent['id'].toString(),
                      child: Text(
                        '${context.strings.isArabic ? parent['name_ar'] : parent['name_en']} · ${parent['code']}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (value) => setState(() => parentId = value),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  return result;
}

String _typeName(AppStrings s, String type) => switch (type) {
  'branch' => s.branch,
  'department' => s.department,
  'project' => s.project,
  _ => s.other,
};

String? _required(String? value) =>
    (value?.trim().length ?? 0) >= 2 && (value?.trim().length ?? 0) <= 120
    ? null
    : 'Required (2–120)';

Future<String?> showUserIdDialog(BuildContext context, String title) async {
  final controller = TextEditingController();
  final form = GlobalKey<FormState>();
  final value = await showDialog<String>(
    context: context,
    builder: (dialog) => MetadataControllerScope(
      controllers: [controller],
      child: AlertDialog(
        title: Text(title),
        content: Form(
          key: form,
          child: TextFormField(
            controller: controller,
            decoration: InputDecoration(labelText: context.strings.userId),
            validator: (input) => (input?.trim().length ?? 0) >= 2
                ? null
                : context.strings.invalidValue,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(context.strings.cancel),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) {
                Navigator.pop(dialog, controller.text.trim());
              }
            },
            child: Text(context.strings.save),
          ),
        ],
      ),
    ),
  );
  return value;
}
