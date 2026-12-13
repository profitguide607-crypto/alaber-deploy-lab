part of 'purchasing_screen.dart';

Future<Map<String, dynamic>?> showPurchaseOrderDialog(
  BuildContext context, {
  String? initialCurrency,
}) async {
  final supplier = TextEditingController();
  final variant = TextEditingController();
  final quantity = TextEditingController();
  final cost = TextEditingController();
  String? currency = initialCurrency;
  final form = GlobalKey<FormState>();
  final result = await showDialog<Map<String, dynamic>>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(context.strings.createPurchaseOrder),
      content: Form(
        key: form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _requiredField(supplier, context.strings.supplier),
              _requiredField(variant, context.strings.variantId),
              _numberField(quantity, context.strings.quantity, minimum: 1),
              _numberField(cost, context.strings.unitCost),
              CurrencySelector(
                value: currency,
                onChanged: (value) => currency = value,
                label: context.strings.functionalCurrency,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog),
          child: Text(context.strings.cancel),
        ),
        FilledButton(
          onPressed: () {
            if (!form.currentState!.validate() || currency == null) return;
            Navigator.pop(dialog, {
              'supplierPartnerId': supplier.text.trim(),
              'currency': currency!,
              'line': {
                'variantId': variant.text.trim(),
                'quantity': int.parse(quantity.text),
                'unitCostMinor': int.parse(cost.text),
              },
            });
          },
          child: Text(context.strings.save),
        ),
      ],
    ),
  );
  supplier.dispose();
  variant.dispose();
  quantity.dispose();
  cost.dispose();
  return result;
}

Widget _requiredField(TextEditingController controller, String label) =>
    TextFormField(
      controller: controller,
      decoration: InputDecoration(labelText: label),
      validator: (value) => value?.trim().isEmpty == true ? 'Required' : null,
    );

Widget _numberField(
  TextEditingController controller,
  String label, {
  int minimum = 0,
}) => TextFormField(
  controller: controller,
  keyboardType: TextInputType.number,
  inputFormatters: [FinancialInputFormatter()],
  decoration: InputDecoration(labelText: label),
  validator: (value) {
    final parsed = int.tryParse(value ?? '');
    return parsed == null || parsed < minimum ? 'Invalid' : null;
  },
);
