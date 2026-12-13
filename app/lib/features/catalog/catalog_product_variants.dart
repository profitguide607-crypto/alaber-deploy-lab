import 'package:flutter/material.dart';

import '../../core/localization/app_strings.dart';

class CatalogVariantDraft {
  CatalogVariantDraft({String sku = '', String name = '', String price = ''})
    : sku = TextEditingController(text: sku),
      name = TextEditingController(text: name),
      price = TextEditingController(text: price),
      barcode = TextEditingController(),
      qrCode = TextEditingController(),
      manufactureDate = TextEditingController(),
      expiryDate = TextEditingController();

  final TextEditingController sku;
  final TextEditingController name;
  final TextEditingController price;
  final TextEditingController barcode;
  final TextEditingController qrCode;
  final TextEditingController manufactureDate;
  final TextEditingController expiryDate;

  void dispose() {
    sku.dispose();
    name.dispose();
    price.dispose();
    barcode.dispose();
    qrCode.dispose();
    manufactureDate.dispose();
    expiryDate.dispose();
  }
}

/// Converts a decimal currency amount without floating-point rounding.
int? catalogAmountToMinor(String raw, int minorUnit) {
  final value = raw.trim();
  if (minorUnit < 0 ||
      minorUnit > 4 ||
      !RegExp(r'^\d+(?:\.\d+)?$').hasMatch(value)) {
    return null;
  }
  final parts = value.split('.');
  if ((parts.length == 2 && parts[1].length > minorUnit) ||
      (minorUnit == 0 && parts.length == 2)) {
    return null;
  }
  final scale = BigInt.from(10).pow(minorUnit);
  final whole = BigInt.tryParse(parts[0]);
  final fraction = BigInt.tryParse(
    parts.length == 1 ? '0' : parts[1].padRight(minorUnit, '0'),
  );
  if (whole == null || fraction == null) return null;
  final amount = whole * scale + fraction;
  if (amount > BigInt.from(9007199254740991)) return null;
  return amount.toInt();
}

List<Map<String, dynamic>>? catalogVariantsPayload(
  List<CatalogVariantDraft> variants,
  int minorUnit,
) {
  if (variants.isEmpty) return null;
  final payload = <Map<String, dynamic>>[];
  for (final variant in variants) {
    final sku = variant.sku.text.trim();
    final name = variant.name.text.trim();
    final rawPrice = variant.price.text.trim();
    final amount = rawPrice.isEmpty
        ? null
        : catalogAmountToMinor(rawPrice, minorUnit);
    if (!RegExp(r'^[A-Za-z0-9._-]{1,80}$').hasMatch(sku) ||
        name.isEmpty ||
        (rawPrice.isNotEmpty && amount == null)) {
      return null;
    }
    payload.add({
      'sku': sku,
      'name': name,
      'itemKind': 'stock',
      'priceMinor': ?amount,
      if (variant.barcode.text.trim().isNotEmpty) 'barcode': variant.barcode.text.trim(),
      if (variant.qrCode.text.trim().isNotEmpty) 'qrCode': variant.qrCode.text.trim(),
      if (variant.manufactureDate.text.trim().isNotEmpty) 'manufactureDate': variant.manufactureDate.text.trim(),
      if (variant.expiryDate.text.trim().isNotEmpty) 'expiryDate': variant.expiryDate.text.trim(),
    });
  }
  return payload;
}

class CatalogVariantsEditor extends StatelessWidget {
  const CatalogVariantsEditor({
    super.key,
    required this.variants,
    required this.currency,
    required this.minorUnit,
    required this.onAdd,
    required this.onRemove,
  });

  final List<CatalogVariantDraft> variants;
  final String currency;
  final int minorUnit;
  final VoidCallback onAdd;
  final ValueChanged<int> onRemove;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < variants.length; index++) ...[
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${s.variantName} ${index + 1}',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      IconButton(
                        tooltip: s.remove,
                        onPressed: variants.length == 1
                            ? null
                            : () => onRemove(index),
                        icon: const Icon(Icons.delete_outline),
                      ),
                    ],
                  ),
                  _input(
                    context,
                    variants[index].sku,
                    s.sku,
                    validator: (value) =>
                        RegExp(r'^[A-Za-z0-9._-]{1,80}$')
                            .hasMatch(value?.trim() ?? '')
                        ? null
                        : s.invalidField,
                  ),
                  _input(
                    context,
                    variants[index].name,
                    s.variantName,
                    validator: (value) => (value?.trim().isNotEmpty ?? false)
                        ? null
                        : s.invalidField,
                  ),
                  _input(
                    context,
                    variants[index].price,
                    '${s.unitPrice} — ${s.companyCurrency}: $currency',
                    keyboard: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    validator: (value) {
                      final raw = value?.trim() ?? '';
                      return raw.isEmpty ||
                              catalogAmountToMinor(raw, minorUnit) != null
                          ? null
                          : s.invalidAmount;
                    },
                  ),
                  _input(
                    context,
                    variants[index].barcode,
                    s.isArabic ? 'الباركود (اختياري)' : 'Barcode (optional)',
                    validator: (_) => null,
                  ),
                  _input(
                    context,
                    variants[index].qrCode,
                    s.isArabic ? 'رمز QR (اختياري)' : 'QR code (optional)',
                    validator: (_) => null,
                  ),
                  _input(
                    context,
                    variants[index].manufactureDate,
                    s.isArabic ? 'تاريخ التصنيع ISO (اختياري)' : 'Manufacture date ISO (optional)',
                    validator: (_) => null,
                  ),
                  _input(
                    context,
                    variants[index].expiryDate,
                    s.isArabic ? 'تاريخ الانتهاء ISO (اختياري)' : 'Expiry date ISO (optional)',
                    validator: (_) => null,
                  ),
                ],
              ),
            ),
          ),
        ],
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.add),
            label: Text(s.isArabic ? 'إضافة متغير' : 'Add variant'),
          ),
        ),
      ],
    );
  }

  Widget _input(
    BuildContext context,
    TextEditingController controller,
    String label, {
    TextInputType? keyboard,
    required FormFieldValidator<String> validator,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextFormField(
      controller: controller,
      keyboardType: keyboard,
      decoration: InputDecoration(labelText: label),
      validator: validator,
    ),
  );
}
