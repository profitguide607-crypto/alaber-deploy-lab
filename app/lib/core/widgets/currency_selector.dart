import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/catalog/catalog_repository.dart';

/// A single code picker for already-authorized projections or the registry.
/// It never invents a fallback currency and never allows free-text codes.
class CurrencyCodeField extends StatelessWidget {
  const CurrencyCodeField({
    super.key,
    required this.codes,
    required this.value,
    required this.onChanged,
    this.label = 'العملة',
    this.required = true,
    this.enabled = true,
    this.helperText,
  });
  final Iterable<String> codes;
  final String? value, helperText;
  final String label;
  final bool required, enabled;
  final ValueChanged<String?> onChanged;
  @override
  Widget build(BuildContext context) {
    final values =
        codes
            .map((c) => c.trim().toUpperCase())
            .where((c) => RegExp(r'^[A-Z]{3}$').hasMatch(c))
            .toSet()
            .toList()
          ..sort();
    final selected = values.contains(value) ? value : null;
    return DropdownButtonFormField<String>(
      key: ValueKey('currency-$selected-${values.join(',')}'),
      initialValue: selected,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        hintText: 'اختر العملة',
        helperText: helperText,
        helperMaxLines: 4,
      ),
      items: [
        for (final code in values)
          DropdownMenuItem(
            value: code,
            child: Text(code, textDirection: TextDirection.ltr),
          ),
      ],
      onChanged: enabled && values.isNotEmpty ? onChanged : null,
      validator: (v) =>
          required && v == null ? 'اختر عملة مسجلة ومتاحة لهذا الحساب.' : null,
    );
  }
}

class CurrencySelector extends ConsumerWidget {
  const CurrencySelector({
    super.key,
    required this.value,
    required this.onChanged,
    this.allowedCodes,
    this.label = 'العملة',
    this.enabled = true,
  });
  final String? value;
  final ValueChanged<String?> onChanged;
  final Iterable<String>? allowedCodes;
  final String label;
  final bool enabled;
  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(currenciesProvider)
      .when(
        loading: () => const LinearProgressIndicator(),
        error: (_, _) => TextButton.icon(
          onPressed: () => ref.invalidate(currenciesProvider),
          icon: const Icon(Icons.refresh),
          label: const Text('إعادة تحميل العملات'),
        ),
        data: (units) => CurrencyCodeField(
          codes: units
              .map((u) => u.code)
              .where((c) => allowedCodes == null || allowedCodes!.contains(c)),
          value: value,
          onChanged: onChanged,
          label: label,
          enabled: enabled,
        ),
      );
}

class CurrencyMultiSelect extends ConsumerWidget {
  const CurrencyMultiSelect({
    super.key,
    required this.selected,
    required this.onChanged,
    this.allowedCodes,
    this.enabled = true,
  });
  final Set<String> selected;
  final ValueChanged<Set<String>> onChanged;
  final Iterable<String>? allowedCodes;
  final bool enabled;
  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(currenciesProvider)
      .when(
        loading: () => const LinearProgressIndicator(),
        error: (_, _) => TextButton(
          onPressed: () => ref.invalidate(currenciesProvider),
          child: const Text('إعادة تحميل العملات'),
        ),
        data: (units) {
          final codes =
              units
                  .map((u) => u.code)
                  .where(
                    (c) => allowedCodes == null || allowedCodes!.contains(c),
                  )
                  .toSet()
                  .toList()
                ..sort();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'عملات الحساب',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              if (codes.isEmpty)
                const Text('لا توجد عملات مسجلة يدعمها حساب الأستاذ المحدد.'),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  for (final code in codes)
                    FilterChip(
                      label: Text(code, textDirection: TextDirection.ltr),
                      selected: selected.contains(code),
                      onSelected: !enabled
                          ? null
                          : (active) {
                              final next = {...selected};
                              active ? next.add(code) : next.remove(code);
                              onChanged(next);
                            },
                    ),
                ],
              ),
            ],
          );
        },
      );
}
