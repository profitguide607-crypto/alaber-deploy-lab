import 'package:flutter/material.dart';

import '../../core/localization/app_strings.dart';
import 'catalog_repository.dart';
import 'inventory_amount_parser.dart';
import 'inventory_movement_models.dart';
import 'inventory_receipt_lines.dart';
import 'inventory_variant_search.dart';

Future<StockMovementDraft?> showStockMovementDialog(
  BuildContext context, {
  required List<Map<String, dynamic>> variants,
  required CurrencyUnit? currency,
  required bool receipt,
  required Future<List<Map<String, dynamic>>> Function(String query)
  searchVariants,
}) async {
  final form = GlobalKey<FormState>();
  final query = TextEditingController();
  final reference = TextEditingController();
  final quantity = TextEditingController();
  final unitCost = TextEditingController();
  final digits = currency?.minorUnit ?? 2;
  var selectedId = variants.isEmpty
      ? ''
      : variants.first['variant_id'].toString();
  var receiptType = 'opening';
  var direction = 'increase';
  final receiptLines = <StockMovementLineDraft>[];
  var receiptLineError = '';
  var filter = '';
  var availableVariants = variants;
  var searching = false;
  var searchFailed = false;
  var dialogOpen = true;
  var searchGeneration = 0;
  final searchErrorText = context.strings.networkError;
  final result = await showDialog<StockMovementDraft>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (dialog, setDialogState) {
        final filtered = availableVariants.where((item) {
          final needle = filter.trim().toLowerCase();
          if (needle.isEmpty) return true;
          return '${item['variant_sku']} ${item['product_sku']} ${item['product_name_ar']} ${item['product_name_en']} ${item['variant_name']}'
              .toLowerCase()
              .contains(needle);
        }).toList();
        if (!filtered.any(
          (item) => item['variant_id'].toString() == selectedId,
        )) {
          selectedId = filtered.isEmpty
              ? ''
              : filtered.first['variant_id'].toString();
        }
        final selected = availableVariants
            .where((item) => item['variant_id'].toString() == selectedId)
            .firstOrNull;
        final selectedName = selected == null
            ? ''
            : (context.strings.isArabic
                  ? selected['product_name_ar']
                  : selected['product_name_en'] ?? selected['product_name_ar']);
        final needsCost = receipt || direction == 'increase';
        return PopScope<StockMovementDraft>(
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) dialogOpen = false;
          },
          child: AlertDialog(
            title: Text(
              receipt
                  ? context.strings.receiveStock
                  : context.strings.adjustStock,
            ),
            content: SizedBox(
              width: 460,
              child: Form(
                key: form,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (receipt)
                        DropdownButtonFormField<String>(
                          initialValue: receiptType,
                          decoration: InputDecoration(
                            labelText: context.strings.stockReceiptType,
                          ),
                          items: [
                            DropdownMenuItem(
                              value: 'opening',
                              child: Text(context.strings.openingStock),
                            ),
                            DropdownMenuItem(
                              value: 'purchase',
                              child: Text(context.strings.purchaseReceipt),
                            ),
                          ],
                          onChanged: (value) => setDialogState(
                            () => receiptType = value ?? 'opening',
                          ),
                        )
                      else
                        DropdownButtonFormField<String>(
                          initialValue: direction,
                          decoration: InputDecoration(
                            labelText: context.strings.movementType,
                          ),
                          items: [
                            DropdownMenuItem(
                              value: 'increase',
                              child: Text(context.strings.increaseStock),
                            ),
                            DropdownMenuItem(
                              value: 'decrease',
                              child: Text(context.strings.decreaseStock),
                            ),
                          ],
                          onChanged: (value) => setDialogState(
                            () => direction = value ?? 'increase',
                          ),
                        ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: query,
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                          labelText: context.strings.searchStockVariant,
                          hintText: context.strings.stockVariantSearchHint,
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: IconButton(
                            tooltip: context.strings.searchStockVariant,
                            icon: const Icon(Icons.manage_search),
                            onPressed: () => searchInventoryVariants(
                              query.text,
                              searchVariants,
                              setDialogState,
                              (items) => availableVariants = items,
                              (value) => searching = value,
                              (value) => searchFailed = value,
                              (value) => filter = value,
                              () => ++searchGeneration,
                              () => searchGeneration,
                              () => dialogOpen,
                              searchErrorText,
                            ),
                          ),
                        ),
                        onChanged: (value) => setDialogState(() {
                          filter = value;
                          searchGeneration++;
                          searching = false;
                          searchFailed = false;
                          if (value.trim().isEmpty) {
                            availableVariants = variants;
                          }
                        }),
                        onSubmitted: (value) => searchInventoryVariants(
                          value,
                          searchVariants,
                          setDialogState,
                          (items) => availableVariants = items,
                          (value) => searching = value,
                          (value) => searchFailed = value,
                          (value) => filter = value,
                          () => ++searchGeneration,
                          () => searchGeneration,
                          () => dialogOpen,
                          searchErrorText,
                        ),
                      ),
                      if (searching) const LinearProgressIndicator(),
                      if (searchFailed) Text(searchErrorText),
                      DropdownButtonFormField<String>(
                        key: ValueKey(selectedId),
                        initialValue: selectedId.isEmpty ? null : selectedId,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: context.strings.stockVariant,
                        ),
                        items: filtered
                            .map(
                              (item) => DropdownMenuItem(
                                value: item['variant_id'].toString(),
                                child: Text(
                                  '${context.strings.isArabic ? item['product_name_ar'] : item['product_name_en'] ?? item['product_name_ar']} · ${item['variant_sku']} · ${item['variant_name']}',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (value) =>
                            setDialogState(() => selectedId = value ?? ''),
                        validator: (value) =>
                            value == null ? context.strings.invalidField : null,
                      ),
                      TextFormField(
                        controller: reference,
                        maxLength: 200,
                        decoration: InputDecoration(
                          labelText: context.strings.stockReference,
                          hintText: context.strings.stockReferenceHint,
                        ),
                        validator: (value) => (value?.trim().length ?? 0) < 3
                            ? context.strings.invalidField
                            : null,
                      ),
                      TextFormField(
                        controller: quantity,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: context.strings.quantity,
                          hintText: context.strings.stockQuantityHint,
                        ),
                        validator: (value) {
                          final number = int.tryParse(value ?? '');
                          return number == null || number < 1 || number > 100000
                              ? context.strings.invalidField
                              : null;
                        },
                      ),
                      if (needsCost)
                        TextFormField(
                          controller: unitCost,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            labelText:
                                '${context.strings.stockUnitCost} (${currency?.code ?? ''})',
                            hintText: context.strings.unitCostHint,
                          ),
                          validator: (value) {
                            final minor = parseInventoryMinorAmount(
                              value ?? '',
                              digits,
                            );
                            return minor == null ||
                                    minor < 1 ||
                                    minor > 1000000000000
                                ? context.strings.invalidField
                                : null;
                          },
                        ),
                      if (receipt) ...[
                        const SizedBox(height: 8),
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: OutlinedButton.icon(
                            onPressed: () {
                              final count = int.tryParse(quantity.text.trim());
                              final cost = parseInventoryMinorAmount(
                                unitCost.text,
                                digits,
                              );
                              if ((reference.text.trim().length < 3) ||
                                  count == null ||
                                  count < 1 ||
                                  count > 100000 ||
                                  cost == null ||
                                  cost < 1 ||
                                  selected == null) {
                                setDialogState(
                                  () => receiptLineError =
                                      context.strings.invalidField,
                                );
                                return;
                              }
                              if (receiptLines.length >= 200 ||
                                  receiptLines.any(
                                    (line) => line.variantId == selectedId,
                                  )) {
                                setDialogState(
                                  () => receiptLineError =
                                      context.strings.operationConflict,
                                );
                                return;
                              }
                              setDialogState(() {
                                receiptLines.add(
                                  StockMovementLineDraft(
                                    variantId: selectedId,
                                    variantLabel:
                                        '$selectedName · ${selected['variant_sku']}',
                                    quantity: count,
                                    unitCostMinor: cost,
                                  ),
                                );
                                quantity.clear();
                                unitCost.clear();
                                receiptLineError = '';
                              });
                            },
                            icon: const Icon(Icons.add),
                            label: Text(context.strings.addStockLine),
                          ),
                        ),
                        InventoryReceiptLines(
                          lines: receiptLines,
                          error: receiptLineError,
                          currency: currency,
                          onRemove: (line) =>
                              setDialogState(() => receiptLines.remove(line)),
                        ),
                      ],
                      if (!receipt && direction == 'decrease')
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Text(
                              context.strings.decreaseCostNote,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  dialogOpen = false;
                  Navigator.pop(dialog);
                },
                child: Text(context.strings.cancel),
              ),
              FilledButton(
                onPressed: () {
                  if (receipt) {
                    final hasUnaddedValues =
                        quantity.text.trim().isNotEmpty ||
                        unitCost.text.trim().isNotEmpty;
                    if (receiptLines.isEmpty ||
                        reference.text.trim().length < 3 ||
                        hasUnaddedValues) {
                      setDialogState(
                        () => receiptLineError = context.strings.invalidField,
                      );
                      return;
                    }
                  } else if (!form.currentState!.validate() ||
                      selected == null) {
                    return;
                  }
                  final count = receipt
                      ? receiptLines.fold<int>(
                          0,
                          (total, line) => total + line.quantity,
                        )
                      : int.parse(quantity.text.trim());
                  dialogOpen = false;
                  Navigator.pop(
                    dialog,
                    StockMovementDraft(
                      variantId: receipt
                          ? receiptLines.first.variantId
                          : selectedId,
                      variantLabel: receipt
                          ? receiptLines.first.variantLabel
                          : '$selectedName · ${selected?['variant_sku']}',
                      reference: reference.text.trim(),
                      quantity: count,
                      receipt: receipt,
                      receiptType: receiptType,
                      direction: direction,
                      receiptLines: List.unmodifiable(receiptLines),
                      unitCostMinor: needsCost && !receipt
                          ? parseInventoryMinorAmount(unitCost.text, digits)
                          : null,
                    ),
                  );
                },
                child: Text(context.strings.next),
              ),
            ],
          ),
        );
      },
    ),
  );
  query.dispose();
  reference.dispose();
  quantity.dispose();
  unitCost.dispose();
  return result;
}
