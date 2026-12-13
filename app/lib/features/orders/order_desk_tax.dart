part of 'order_desk_screens.dart';

// ignore_for_file: invalid_use_of_protected_member
extension _OrderDeskTax on _OrderDeskScreenState {
  Widget _taxAndDiscount(LocalDatabase database, Map<String, dynamic> order) {
    final raw = order['local_tax_snapshot'];
    if (raw is! Map) return const SizedBox.shrink();
    final company = '${order['company_id']}';
    final user = ref.read(sessionProvider).asData?.value;
    final editable =
        order['status'] == 'pending_approval' &&
        widget.mode != OrderDeskMode.settlement &&
        user != null &&
        user.hasPermissionFor(company, 'orders:write') &&
        user.hasPermissionFor(company, 'accounting:write');
    String amount(Object? value) =>
        CatalogMoney2(value as int, '${order['currency']}').format();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('خصم البضائع: ${amount(raw['discount_minor'])}'),
        if (raw['display_mode'] != 'none')
          Text('ضريبة المبيعات: ${amount(raw['tax_minor'])}'),
        if (raw['display_mode'] == 'line')
          for (final line in (raw['lines'] as List).whereType<Map>())
            Text(
              '${line['product_id']} · ضريبة السطر: ${amount(line['tax_minor'])}',
            ),
        if (editable)
          TextButton.icon(
            onPressed: _busy ? null : () => _editDiscount(database, order),
            icon: const Icon(Icons.discount_outlined),
            label: const Text('تعديل الخصم قبل الاعتماد'),
          ),
      ],
    );
  }

  Future<void> _editDiscount(
    LocalDatabase database,
    Map<String, dynamic> order,
  ) async {
    final company = '${order['company_id']}';
    final actor = ref.read(sessionProvider).asData?.value;
    final values = LocalEntityStore(database);
    final currency = '${order['currency']}';
    final digits = values.get('currency', currency)?['minor_unit'];
    if (digits is! int || digits < 0 || digits > 6) {
      showAutoSnack(context, 'أكمل إعداد خانات العملة أولاً.');
      return;
    }
    final form = GlobalKey<FormState>();
    final amount = TextEditingController(
      text: FinancialNumbers.formatMinor(
        order['discount_minor'] as int? ?? 0,
        digits,
      ),
    );
    final reason = TextEditingController();
    _refreshState(() => _busy = true);
    try {
      final approved = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('خصم بضائع موثق قبل الاعتماد'),
          content: ResponsiveDialogBody(
            child: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'يعاد احتساب ضريبة البضائع بعد الخصم، وتبقى خدمة التوصيل مستقلة. لا يمكن تعديل فاتورة معتمدة.',
                  ),
                  TextFormField(
                    controller: amount,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'قيمة الخصم بعملة $currency',
                    ),
                    validator: (text) {
                      try {
                        final value = FinancialNumbers.parseMinor(
                          text ?? '',
                          digits,
                        );
                        if (value >= 0 &&
                            value <= (order['subtotal_minor'] as int)) {
                          return null;
                        }
                      } on FormatException {
                        /* Display a field error, never round user input silently. */
                      }
                      return 'أدخل خصماً غير سالب لا يتجاوز قيمة البضائع.';
                    },
                  ),
                  TextFormField(
                    controller: reason,
                    maxLength: 500,
                    decoration: const InputDecoration(labelText: 'سبب الخصم'),
                    validator: (text) => (text?.trim().length ?? 0) >= 5
                        ? null
                        : 'اكتب سبباً واضحاً من خمسة أحرف على الأقل.',
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                if (form.currentState!.validate()) Navigator.pop(dialog, true);
              },
              child: const Text('حفظ الخصم وإعادة احتساب الضريبة'),
            ),
          ],
        ),
      );
      if (approved != true || !mounted) return;
      if (!identical(database, ref.read(localDatabaseProvider).asData?.value) ||
          !identical(actor, ref.read(sessionProvider).asData?.value) ||
          ref.read(selectedCompanyProvider) != company) {
        throw StateError('discount_context_changed');
      }
      await ref
          .read(localOrderWorkflowProvider)
          .applyDiscount(
            id: '${order['id']}',
            amountMinor: FinancialNumbers.parseMinor(amount.text, digits),
            reason: reason.text,
            expectedTaxHash: '${(order['local_tax_snapshot'] as Map)['hash']}',
            operationId:
                'discount-${DateTime.now().toUtc().microsecondsSinceEpoch}',
          );
      ref.invalidate(ordersProvider);
      if (mounted) {
        showAutoSnack(context, 'حُفظ الخصم وأعيد احتساب الضريبة والإجمالي.');
      }
    } catch (_) {
      if (mounted) {
        showAutoSnack(context, 'لم يُحفظ الخصم. حدّث الطلب وراجع الصلاحيات وحالة الاعتماد وإثباتات الدفع.',);
      }
    } finally {
      amount.dispose();
      reason.dispose();
      if (mounted) _refreshState(() => _busy = false);
    }
  }
}
