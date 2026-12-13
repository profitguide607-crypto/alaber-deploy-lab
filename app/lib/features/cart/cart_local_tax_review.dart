part of 'cart_screen.dart';

// ignore_for_file: invalid_use_of_protected_member
extension _LocalTaxReview on _CheckoutPanelState {
  Future<String?> _reviewLocalTaxQuote(
    String company,
    String warehouse,
    DeliveryQuote delivery,
  ) async {
    final actor = ref.read(sessionProvider).asData?.value;
    final db = await ref.read(localDatabaseProvider.future);
    if (!mounted ||
        !identical(actor, ref.read(sessionProvider).asData?.value)) {
      return null;
    }
    final quote = LocalSalesTax(LocalEntityStore(db)).quote(
      company: company,
      warehouse: warehouse,
      currency: widget.currency,
      items: widget.items,
      delivery: delivery.amountMinor,
    );
    String amount(Object? v) =>
        _CheckoutPanelState._money(v as int, widget.currency);
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('مراجعة المبلغ النهائي المحلي'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('البضائع قبل الخصم: ${amount(quote['subtotal_minor'])}'),
              if (quote['discount_minor'] != 0)
                Text('خصم موثق: ${amount(quote['discount_minor'])}'),
              Text('التوصيل: ${amount(quote['delivery_fee_minor'])}'),
              if (quote['display_mode'] != 'none')
                Text('ضريبة المبيعات: ${amount(quote['tax_minor'])}'),
              if (quote['display_mode'] == 'line')
                for (final line in (quote['lines'] as List).whereType<Map>())
                  Text(
                    '${line['product_id']} · ضريبة السطر: ${amount(line['tax_minor'])}',
                  ),
              Text(
                quote['price_mode'] == 'inclusive'
                    ? 'الضريبة مشمولة في السعر؛ لا تضاف مرة ثانية.'
                    : 'الضريبة مضافة إلى السعر.',
              ),
              Text(
                'الإجمالي النهائي: ${amount(quote['total_minor'])}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const Text(
                'يُحفظ السعر والضريبة مع الطلب. تغيير إعدادات لاحقة لا يغيّر مستندك. مرجع التحويل ليس إثبات قبض.',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('اعتماد وإرسال الطلب'),
          ),
        ],
      ),
    );
    if (accepted != true ||
        !mounted ||
        !identical(actor, ref.read(sessionProvider).asData?.value) ||
        !identical(db, ref.read(localDatabaseProvider).asData?.value) ||
        ref.read(selectedCompanyProvider) != company ||
        ref.read(selectedWarehouseProvider) != warehouse) {
      return null;
    }
    return quote['hash'] as String;
  }
}
