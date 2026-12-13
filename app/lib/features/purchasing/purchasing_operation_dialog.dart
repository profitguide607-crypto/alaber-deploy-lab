import 'package:flutter/material.dart';
import '../../core/localization/app_strings.dart';

Future<Map<String, dynamic>?> showPurchasingOperationDialog(BuildContext context, {required String action}) async {
  final form = GlobalKey<FormState>();
  final warehouse = TextEditingController();
  final reference = TextEditingController();
  final variant = TextEditingController();
  final quantity = TextEditingController(text: '1');
  final unitCost = TextEditingController(text: '0');
  final account = TextEditingController();
  final amount = TextEditingController(text: '0');
  final receive = action == 'receive';
  final pay = action == 'pay';
  final result = await showDialog<Map<String, dynamic>>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(receive ? context.strings.receive : pay ? context.strings.paySupplier : context.strings.returnGoods),
      content: Form(
        key: form,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (!pay) _required(warehouse, context.strings.warehouseId),
            _required(reference, context.strings.reference),
            if (!pay) _required(variant, context.strings.variantId),
            if (!pay) _number(quantity, context.strings.quantity, minimum: 1),
            if (receive) _number(unitCost, context.strings.unitCost, minimum: 0),
            if (pay) _required(account, context.strings.paymentAccount),
            if (pay) _number(amount, context.strings.amount, minimum: 1),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog), child: Text(context.strings.cancel)),
        FilledButton(onPressed: () {
          if (!form.currentState!.validate()) return;
          final body = <String, dynamic>{
            if (!pay) 'warehouseId': warehouse.text.trim(),
            'reference': reference.text.trim(),
            if (!pay) 'lines': [
              {'variantId': variant.text.trim(), 'quantity': int.parse(quantity.text), if (receive) 'unitCostMinor': int.parse(unitCost.text)},
            ],
            if (pay) 'paymentAccountId': account.text.trim(),
            if (pay) 'amountMinor': int.parse(amount.text),
          };
          Navigator.pop(dialog, body);
        }, child: Text(context.strings.save)),
      ],
    ),
  );
  for (final controller in [warehouse, reference, variant, quantity, unitCost, account, amount]) { controller.dispose(); }
  return result;
}

Widget _required(TextEditingController controller, String label) => TextFormField(
  controller: controller,
  decoration: InputDecoration(labelText: label),
  validator: (value) => value?.trim().isEmpty == true ? 'Required' : null,
);

Widget _number(TextEditingController controller, String label, {required int minimum}) => TextFormField(
  controller: controller,
  keyboardType: TextInputType.number,
  decoration: InputDecoration(labelText: label),
  validator: (value) { final number = int.tryParse(value ?? ''); return number == null || number < minimum ? 'Invalid' : null; },
);
