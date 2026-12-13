import 'package:flutter/material.dart';

import '../orders/customer_statement_repository.dart';

class ManualSalesTenderSelection {
  const ManualSalesTenderSelection({
    required this.canUseCredit,
    required this.paymentMethod,
  });

  final bool canUseCredit;
  final String? paymentMethod;
}

ManualSalesTenderSelection resolveManualSalesTender({
  required List<StatementCustomer> customers,
  required String? customerId,
  required bool canUseCash,
  required String preferredMethod,
}) {
  // كلا الخيارين متاحان دائماً: نقدي وآجل. الآجل يرحّل على الذمم محلياً
  // دون شروط صلاحية إضافية، والنقدي يتطلب صلاحية القبض فقط.
  final paymentMethod = preferredMethod == 'cash' && canUseCash
      ? 'cash'
      : 'credit';
  return ManualSalesTenderSelection(
    canUseCredit: true,
    paymentMethod: paymentMethod,
  );
}

class ManualSalesPaymentSelector extends StatelessWidget {
  const ManualSalesPaymentSelector({
    required this.selection,
    required this.canUseCash,
    required this.onChanged,
    super.key,
  });

  final ManualSalesTenderSelection selection;
  final bool canUseCash;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final paymentMethod = selection.paymentMethod;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'cash', label: Text('نقداً')),
            ButtonSegment(value: 'credit', label: Text('آجل')),
          ],
          selected: <String>{paymentMethod ?? 'cash'},
          onSelectionChanged: (value) => onChanged(value.first),
        ),
      ],
    );
  }
}
