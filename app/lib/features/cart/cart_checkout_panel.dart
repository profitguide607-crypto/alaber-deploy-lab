part of 'cart_screen.dart';

class _CheckoutPanel extends ConsumerStatefulWidget {
  const _CheckoutPanel({
    super.key,
    required this.items,
    required this.subtotalMinor,
    required this.currency,
    required this.enabled,
  });
  final List<Map<String, dynamic>> items;
  final int subtotalMinor;
  final String currency;
  final bool enabled;
  @override
  ConsumerState<_CheckoutPanel> createState() => _CheckoutPanelState();
}

class _CheckoutPanelState extends ConsumerState<_CheckoutPanel> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _addressLine = TextEditingController();
  IsoCode _contactCountry = IsoCode.YE;
  String _method = 'cod';
  String? _paymentMethodId;
  String? _paymentCurrency;
  final _reference = TextEditingController();
  final _sender = TextEditingController();
  final _attachment = TextEditingController();
  final _coupon = TextEditingController();
  String? _addressId;
  String? _tierId;
  String? _serviceArea;
  String? _nameError;
  String? _phoneError;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _addressLine.dispose();
    _reference.dispose();
    _sender.dispose();
    _attachment.dispose();
    _coupon.dispose();
    super.dispose();
  }

  static String _money(int value, String code) {
    return CatalogMoney2(value, code).format();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final arabic = context.strings.isArabic;
    final online =
        ref.watch(sessionProvider).asData?.value?.isLocalOnly != true &&
        ref.watch(networkSettingsProvider).allowsNetwork;
    final company = widget.items.first['company_id'].toString();
    final categoryState = ref.watch(
      approvedDeliveryCategoriesProvider((company: company, admin: false)),
    );
    final categories = (categoryState.asData?.value ?? <DeliveryCategory>[])
        .where((c) => c.currency == widget.currency && c.active)
        .toList();
    final tiers = [
      for (final c in categories)
        DeliveryTier(id: c.id, label: c.nameAr, maxKm: 0, feeMinor: c.feeMinor),
    ];
    final effective = DeliveryPolicy(
      currency: widget.currency,
      tiers: tiers,
      freeAboveMinor: 0,
      courierBeyondKm: 0,
      enabled: true,
      allowAgreement: false,
    );
    final selected = _tierId;
    final category = categories.where((c) => c.id == selected).firstOrNull;
    final quote = category == null
        ? null
        : DeliveryQuote(
            amountMinor: category.feeMinor,
            tierId: category.id,
            label: category.nameAr,
            pending: false,
            requiresCourier: false,
            free: category.feeMinor == 0,
          );
    final fee = quote?.amountMinor ?? 0;
    final total = widget.subtotalMinor + fee;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ref
                .watch(addressesProvider)
                .when(
                  loading: () => const LinearProgressIndicator(),
                  error: (_, _) => TextButton(
                    onPressed: () => ref.invalidate(addressesProvider),
                    child: Text(
                      arabic
                          ? 'تعذر تحميل العناوين؛ إعادة المحاولة'
                          : 'Could not load addresses. Retry',
                    ),
                  ),
                  data: (addresses) => CheckoutSavedAddressPicker(
                    addresses: addresses,
                    selected: _addressId,
                    online: online,
                    enabled: !_busy,
                    onManageAddresses: () => context.push('/account'),
                    onSelected: (address) {
                      if (address == null) return;
                      setState(() {
                        _addressId = address.id;
                        _name.text = address.recipient;
                        _phone.text = address.phone;
                        _addressLine.text =
                            '${address.city}، ${address.addressLine}';
                        _serviceArea =
                            category?.serviceAreas.contains(address.city) ==
                                true
                            ? address.city
                            : null;
                      });
                    },
                  ),
                ),
            Text(
              arabic ? 'إتمام الطلب' : 'Checkout',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 10),
            CheckoutIdentityFields(
              name: _name,
              contact: _phone,
              country: _contactCountry,
              onCountry: (value) => setState(() => _contactCountry = value),
              address: _addressLine,
              company: widget.items.first['company_id'].toString(),
              enabled: !_busy,
            ),
            const SizedBox(height: 12),
            if (!online && category?.serviceAreaPolicy == 'listed')
              DropdownButtonFormField<String>(
                key: ValueKey((category!.id, _serviceArea)),
                initialValue: category.serviceAreas.contains(_serviceArea)
                    ? _serviceArea
                    : null,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: arabic ? 'منطقة عنوان التسليم' : 'Delivery area',
                  hintText: arabic ? 'اختر منطقة الخدمة' : 'Choose a service area',
                ),
                items: [
                  for (final area in category.serviceAreas)
                    DropdownMenuItem(value: area, child: Text(area)),
                ],
                onChanged: _busy
                    ? null
                    : (v) => setState(() => _serviceArea = v),
              ),
            if (categoryState.isLoading) const LinearProgressIndicator(),
            if (categoryState.hasError)
              TextButton(
                onPressed: () => ref.invalidate(
                  approvedDeliveryCategoriesProvider((
                    company: company,
                    admin: false,
                  )),
                ),
                child: Text(
                  arabic
                      ? 'تعذر تحميل فئات التوصيل المعتمدة؛ إعادة المحاولة'
                      : 'Could not load approved delivery options. Retry',
                ),
              ),
            Text(
              categories.isEmpty
                  ? (arabic
                        ? 'لا فئات توصيل معتمدة بعملة الطلب؛ أضفها من إدارة الشحن.'
                        : 'No approved delivery categories in the order currency. Configure them in shipping settings.')
                  : (arabic ? 'فئة التوصيل المعتمدة' : 'Approved delivery category'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            CheckoutDeliveryPicker(
              tiers: tiers,
              selected: _tierId,
              enabled:
                  !_busy && !categoryState.isLoading && !categoryState.hasError,
              formatFee: (amount) => _money(amount, widget.currency),
              onChanged: (id) => setState(() {
                _tierId = id;
                _serviceArea = null;
              }),
            ),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: [
                ButtonSegment(
                  value: 'cod',
                  label: Text(arabic ? 'عند الاستلام' : 'Cash on delivery'),
                ),
                ButtonSegment(
                  value: 'wallet',
                  label: Text(arabic ? 'محفظة' : 'Wallet'),
                  enabled: !online,
                ),
                ButtonSegment(
                  value: 'bank',
                  label: Text(arabic ? 'تحويل بنكي' : 'Bank transfer'),
                  enabled: !online,
                ),
              ],
              selected: {_method},
              showSelectedIcon: false,
              onSelectionChanged: _busy
                  ? null
                  : (value) => setState(() {
                      _method = value.first;
                      _paymentCurrency = widget.currency;
                      _paymentMethodId = null;
                      _reference.clear();
                    }),
            ),
            const SizedBox(height: 12),
            CheckoutPaymentFields(
              companyId: widget.items.first['company_id'].toString(),
              currency: _paymentCurrency ?? widget.currency,
              orderCurrency: widget.currency,
              onCurrencyChanged: (code) => setState(() {
                _paymentCurrency = code;
                _paymentMethodId = null;
                _reference.clear();
              }),
              kind: _method,
              methodId: _paymentMethodId,
              reference: _reference,
              sender: _sender,
              attachment: _attachment,
              localProof: !online,
              enabled: !_busy,
              onMethodChanged: (id) => setState(() {
                _paymentMethodId = id;
                _reference.clear();
              }),
            ),
            if (online)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: TextField(
                  controller: _coupon,
                  decoration: InputDecoration(
                    labelText: arabic ? 'كوبون الخصم' : 'Discount coupon',
                    hintText: arabic ? 'أدخل الكود إن وجد' : 'Enter code if available',
                  ),
                ),
              ),
            const SizedBox(height: 12),
            _SummaryRow(
              label: arabic ? 'المجموع' : 'Subtotal',
              value: _money(widget.subtotalMinor, widget.currency),
            ),
            _SummaryRow(
              label: arabic ? 'التوصيل' : 'Delivery',
              value: quote == null
                  ? (arabic ? 'اختر النطاق' : 'Select delivery area')
                  : (quote.pending
                        ? quote.label
                        : _money(quote.amountMinor, widget.currency)),
              muted: quote?.pending ?? false,
            ),
            if (online)
              Text(
                arabic
                    ? 'الإجمالي المعروض مبدئي قبل خصم/ضريبة السيرفر. ستراجع المبلغ النهائي وفئة التوصيل قبل إرسال الطلب.'
                    : 'This total is an estimate before server discounts/taxes. Review the final amount and delivery option before placing the order.',
              ),
            const Divider(height: 18),
            _SummaryRow(
              label: arabic ? 'الإجمالي' : 'Total',
              value: quote?.pending == true
                  ? (arabic ? 'يُحدَّد بعد الموافقة' : 'Set after approval')
                  : _money(total, widget.currency),
              strong: true,
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _busy || !widget.enabled || quote == null
                  ? null
                  : () => _submit(effective, quote),
              icon: _busy
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send_outlined, size: 18),
              label: Text(context.strings.placeOrder),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.value,
    this.strong = false,
    this.muted = false,
  });
  final String label;
  final String value;
  final bool strong;
  final bool muted;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = strong
        ? theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900)
        : theme.textTheme.bodyMedium?.copyWith(
            color: muted ? theme.colorScheme.outline : null,
          );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Text(label, style: style),
          const Spacer(),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: style,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.message, required this.retry});
  final String message;
  final VoidCallback retry;
  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(message),
        TextButton(onPressed: retry, child: Text(context.strings.retry)),
      ],
    ),
  );
}
