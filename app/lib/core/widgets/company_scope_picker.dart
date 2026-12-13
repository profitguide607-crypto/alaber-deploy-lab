import 'package:flutter/material.dart';

import '../localization/app_strings.dart';
import '../../features/catalog/catalog_models.dart';

/// One existing company selector presentation, reused in store and account.
/// Its caller supplies the visible rows and repeats all actor permission checks.
class CompanyScopePicker extends StatelessWidget {
  const CompanyScopePicker({
    super.key,
    required this.companies,
    required this.selected,
    required this.onChanged,
  });
  final List<StoreCompany> companies;
  final String? selected;
  final ValueChanged<String?> onChanged;
  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String>(
    key: ValueKey(selected),
    initialValue: companies.any((c) => c.id == selected) ? selected : null,
    decoration: InputDecoration(
      labelText: context.strings.selectCompany,
      prefixIcon: const Icon(Icons.storefront_outlined),
    ),
    items: companies
        .map(
          (c) => DropdownMenuItem(
            value: c.id,
            child: Text(
              '${c.nameFor(context.strings.isArabic)} · ${c.currency}',
            ),
          ),
        )
        .toList(),
    onChanged: onChanged,
  );
}
