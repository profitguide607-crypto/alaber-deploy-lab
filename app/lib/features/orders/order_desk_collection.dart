part of 'order_desk_screens.dart';

extension _OrderDeskCollection on _OrderDeskScreenState {
  Widget _line(
    Map<String, dynamic> order,
    int index,
    Map<String, dynamic> line,
  ) {
    final quantity = (line['quantity'] as num?)?.toInt() ?? 0;
    final price = (line['unit_price_minor'] as num?)?.toInt() ?? 0;
    final currency = order['currency']?.toString() ?? 'YER';
    final editable =
        order['status'] == 'pending_approval' &&
        order['payment_status'] != 'awaiting_review' &&
        widget.mode != OrderDeskMode.settlement;
    return Card(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SizedBox(
                  width: 48,
                  height: 48,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: CatalogImageView(
                      url: line['image_url']?.toString(),
                      fit: BoxFit.contain,
                      semanticLabel: line['product_name']?.toString(),
                      fallback: const Icon(Icons.image_outlined),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('${line['product_name'] ?? line['sku'] ?? ''}'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text('سعر الوحدة: ${CatalogMoney2(price, currency).format()}'),
            Text('الكمية: $quantity'),
            Text(
              'إجمالي البند: ${CatalogMoney2(price * quantity, currency).format()}',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            if (editable)
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  IconButton(
                    tooltip: 'زيادة الكمية',
                    onPressed: _busy
                        ? null
                        : () => _quantity(order, index, quantity + 1),
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                  Text('$quantity'),
                  IconButton(
                    tooltip: 'تقليل الكمية',
                    onPressed: _busy || quantity <= 1
                        ? null
                        : () => _quantity(order, index, quantity - 1),
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  IconButton(
                    tooltip: 'حذف المنتج',
                    onPressed: _busy ? null : () => _quantity(order, index, 0),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _quantity(
    Map<String, dynamic> order,
    int index,
    int quantity,
  ) async {
    _refreshState(() => _busy = true);
    try {
      await ref
          .read(localOrderWorkflowProvider)
          .editQuantity('${order['id']}', index, quantity);
      ref.invalidate(ordersProvider);
    } catch (_) {
      if (mounted) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('تعذر تعديل الطلب'),
            content: const Text(
              'يجب بقاء منتج واحد على الأقل، ولا يمكن تعديل طلب معتمد.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('حسناً'),
              ),
            ],
          ),
        );
      }
    } finally {
      if (mounted) _refreshState(() => _busy = false);
    }
  }

  Future<bool> _collect(Map<String, dynamic> order) async {
    final company = '${order['company_id']}';
    final destination = ref.read(paymentDestinationStoreProvider);
    final banks = await destination.list('bank_account', company);
    final wallets = await destination.list('wallet_account', company);
    if (!mounted) return false;
    final result = await showDialog<({int amount, String type, String id})>(
      context: context,
      builder: (_) => _CollectionDialog(
        order: order,
        banks: banks,
        wallets: wallets,
        digits:
            (LocalEntityStore(ref.read(localDatabaseProvider).requireValue)
                        .get('currency', '${order['currency']}')?['minor_unit']
                    as num?)
                ?.toInt() ??
            ('${order['currency']}' == 'YER' ? 0 : 2),
      ),
    );
    if (result == null) return false;
    await ref
        .read(localOrderWorkflowProvider)
        .collect(
          id: '${order['id']}',
          amount: result.amount,
          destinationType: result.type,
          destinationId: result.id,
          operationId: 'collect-${DateTime.now().microsecondsSinceEpoch}',
        );
    if (mounted) {
      await promptMembershipAfterCollection(
        context,
        ref,
        companyId: company,
        invoiceOrderReference: '${order['id']}',
        receipt: const {},
      );
    }
    return true;
  }
}

class _CollectionDialog extends StatefulWidget {
  const _CollectionDialog({
    required this.order,
    required this.banks,
    required this.wallets,
    required this.digits,
  });
  final int digits;
  final Map<String, dynamic> order;
  final List<Map<String, dynamic>> banks, wallets;
  @override
  State<_CollectionDialog> createState() => _CollectionDialogState();
}

class _CollectionDialogState extends State<_CollectionDialog> {
  final amount = TextEditingController();
  final form = GlobalKey<FormState>();
  String selected = 'cash:';
  @override
  void initState() {
    super.initState();
    amount.text = FinancialNumbers.formatMinor(
      (widget.order['balance_minor'] ?? widget.order['total_minor']) as int,
      widget.digits,
    );
  }

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
    title: const Text('تسجيل دفعة'),
    content: ResponsiveDialogBody(
      child: Form(
        key: form,
        child: ResponsiveFormGrid(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'سند قبض مرتبط بالفاتورة: ${widget.order['invoice_number'] ?? widget.order['order_number'] ?? widget.order['id']}',
            ),
            TextFormField(
              controller: amount,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'المبلغ',
                hintText: 'أدخل المبلغ المطلوب تحصيله',
              ),
              validator: (text) {
                int? value;
                try {
                  value = FinancialNumbers.parseMinor(
                    text ?? '',
                    widget.digits,
                  );
                } on FormatException {
                  value = null;
                }
                final balance =
                    (widget.order['balance_minor'] ??
                            widget.order['total_minor'])
                        as int;
                return value == null || value <= 0 || value > balance
                    ? 'أدخل مبلغاً موجباً لا يتجاوز الرصيد.'
                    : null;
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: selected,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'حساب التحصيل'),
              items: [
                const DropdownMenuItem(
                  value: 'cash:',
                  child: Text('الصندوق النقدي'),
                ),
                for (final pair in [
                  ('bank_account', widget.banks),
                  ('wallet_account', widget.wallets),
                ])
                  for (final row in pair.$2.where(
                    (r) => r['is_active'] == true || r['is_active'] == 1,
                  ))
                    DropdownMenuItem(
                      value: '${pair.$1}:${row['id']}',
                      child: Text(
                        '${row['bank_name'] ?? row['provider_name']} · ${row['name_ar']}',
                      ),
                    ),
              ],
              onChanged: (value) {
                if (value != null) setState(() => selected = value);
              },
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('إلغاء'),
      ),
      FilledButton(
        onPressed: () {
          if (!form.currentState!.validate()) return;
          FocusScope.of(context).unfocus();
          final pos = selected.indexOf(':');
          Navigator.pop(context, (
            amount: FinancialNumbers.parseMinor(amount.text, widget.digits),
            type: selected.substring(0, pos),
            id: selected.substring(pos + 1),
          ));
        },
        child: const Text('تأكيد التحصيل'),
      ),
    ],
  );
}
