import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/localization/app_strings.dart';
import 'catalog_repository.dart';

class CatalogStoreFilters {
  const CatalogStoreFilters({
    this.brand,
    this.minPriceMinor,
    this.maxPriceMinor,
    this.sort = 'newest',
    this.inStockOnly = false,
  });

  final String? brand;
  final int? minPriceMinor;
  final int? maxPriceMinor;
  final String sort;
  final bool inStockOnly;

  int get activeCount =>
      (brand == null ? 0 : 1) +
      (minPriceMinor == null ? 0 : 1) +
      (maxPriceMinor == null ? 0 : 1) +
      (sort == 'newest' ? 0 : 1) +
      (inStockOnly ? 1 : 0);
}

class StoreFilterSheet extends ConsumerStatefulWidget {
  const StoreFilterSheet({
    super.key,
    required this.initial,
    required this.currency,
  });
  final CatalogStoreFilters initial;
  final CurrencyUnit? currency;

  @override
  ConsumerState<StoreFilterSheet> createState() => _StoreFilterSheetState();
}

class _StoreFilterSheetState extends ConsumerState<StoreFilterSheet> {
  late final TextEditingController _minimum = TextEditingController(
    text: _displayAmount(widget.initial.minPriceMinor),
  );
  late final TextEditingController _maximum = TextEditingController(
    text: _displayAmount(widget.initial.maxPriceMinor),
  );
  late String? _brand = widget.initial.brand;
  late String _sort = widget.initial.sort;
  late bool _inStockOnly = widget.initial.inStockOnly;
  String? _error;

  @override
  void dispose() {
    _minimum.dispose();
    _maximum.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final brands = ref.watch(catalogBrandsProvider);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.84;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 16,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        s.filters,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      tooltip: s.clearFilters,
                      onPressed: () =>
                          Navigator.pop(context, const CatalogStoreFilters()),
                      icon: const Icon(Icons.restart_alt),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                brands.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (error, _) => Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      onPressed: () => ref.invalidate(catalogBrandsProvider),
                      icon: const Icon(Icons.refresh),
                      label: Text(s.retry),
                    ),
                  ),
                  data: (items) => DropdownButtonFormField<String?>(
                    key: ValueKey('$_brand:${items.length}'),
                    initialValue: items.any((item) => item.slug == _brand)
                        ? _brand
                        : null,
                    decoration: InputDecoration(
                      labelText: s.brandFilter,
                      prefixIcon: const Icon(Icons.sell_outlined),
                    ),
                    items: [
                      DropdownMenuItem<String?>(
                        value: null,
                        child: Text(s.allBrands),
                      ),
                      for (final item in items)
                        DropdownMenuItem<String?>(
                          value: item.slug,
                          child: Text(item.name),
                        ),
                    ],
                    onChanged: (value) => setState(() => _brand = value),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _minimum,
                        enabled: widget.currency != null,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText:
                              '${s.minimumPrice} (${widget.currency?.code ?? '—'})',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _maximum,
                        enabled: widget.currency != null,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText:
                              '${s.maximumPrice} (${widget.currency?.code ?? '—'})',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _sort,
                  decoration: InputDecoration(
                    labelText: s.sortBy,
                    prefixIcon: const Icon(Icons.sort),
                  ),
                  items: [
                    DropdownMenuItem(
                      value: 'newest',
                      child: Text(s.sortNewest),
                    ),
                    DropdownMenuItem(
                      value: 'price_asc',
                      child: Text(s.sortPriceLowToHigh),
                    ),
                    DropdownMenuItem(
                      value: 'price_desc',
                      child: Text(s.sortPriceHighToLow),
                    ),
                    DropdownMenuItem(value: 'name', child: Text(s.sortName)),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _sort = value);
                  },
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: Text(s.inStockOnly),
                  value: _inStockOnly,
                  onChanged: (value) => setState(() => _inStockOnly = value),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: _apply,
                  icon: const Icon(Icons.search),
                  label: Text(s.applyFilters),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _apply() {
    final unit = widget.currency;
    final minText = _normalize(_minimum.text).trim();
    final maxText = _normalize(_maximum.text).trim();
    final minimum = minText.isEmpty || unit == null
        ? null
        : _parseMinor(minText, unit);
    final maximum = maxText.isEmpty || unit == null
        ? null
        : _parseMinor(maxText, unit);
    if ((minText.isNotEmpty && minimum == null) ||
        (maxText.isNotEmpty && maximum == null) ||
        (minimum != null && maximum != null && minimum > maximum)) {
      setState(() => _error = context.strings.invalidPriceRange);
      return;
    }
    Navigator.pop(
      context,
      CatalogStoreFilters(
        brand: _brand,
        minPriceMinor: minimum,
        maxPriceMinor: maximum,
        sort: _sort,
        inStockOnly: _inStockOnly,
      ),
    );
  }

  String _displayAmount(int? minor) {
    if (minor == null || widget.currency == null) return '';
    final digits = widget.currency!.minorUnit.clamp(0, 4);
    var scale = 1;
    for (var index = 0; index < digits; index++) {
      scale *= 10;
    }
    if (digits == 0) return '$minor';
    final absolute = minor.abs();
    return '${minor < 0 ? '-' : ''}${absolute ~/ scale}.${(absolute % scale).toString().padLeft(digits, '0')}';
  }

  String _normalize(String value) =>
      value.replaceAll('٫', '.').replaceAllMapped(RegExp('[٠-٩۰-۹]'), (match) {
        final rune = match.group(0)!.runes.single;
        final digit = rune >= 0x06f0 ? rune - 0x06f0 : rune - 0x0660;
        return '$digit';
      });

  int? _parseMinor(String raw, CurrencyUnit unit) {
    if (!RegExp(r'^\d+(?:\.\d{1,4})?$').hasMatch(raw)) return null;
    final parts = raw.split('.');
    final digits = unit.minorUnit.clamp(0, 4);
    if ((digits == 0 && parts.length > 1) ||
        (parts.length == 2 && parts[1].length > digits)) {
      return null;
    }
    var scale = 1;
    for (var index = 0; index < digits; index++) {
      scale *= 10;
    }
    final whole = int.tryParse(parts.first);
    final fraction = parts.length == 1
        ? 0
        : int.tryParse(parts[1].padRight(digits, '0'));
    if (whole == null || fraction == null) return null;
    const maxSafe = 9007199254740991;
    if (whole > (maxSafe - fraction) ~/ scale) return null;
    return whole * scale + fraction;
  }
}
