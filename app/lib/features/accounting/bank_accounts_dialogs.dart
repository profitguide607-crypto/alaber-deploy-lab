part of 'bank_accounts_screen.dart';

class _PaymentMethodFields extends ConsumerStatefulWidget {
  const _PaymentMethodFields({
    required this.s,
    required this.banks,
    required this.wallets,
  });
  final BankAccountsStrings s;
  final List<BankLedgerAccount> banks;
  final List<WalletLedgerAccount> wallets;
  @override
  ConsumerState<_PaymentMethodFields> createState() =>
      _PaymentMethodFieldsState();
}

class _PaymentMethodFieldsState extends ConsumerState<_PaymentMethodFields> {
  final form = GlobalKey<FormState>();
  final label = TextEditingController(), instructions = TextEditingController();
  String type = 'bank_transfer';
  String? destination, currency;
  @override
  void dispose() {
    label.dispose();
    instructions.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final wallet = type == 'wallet_transfer';
    final ids = wallet
        ? widget.wallets.map((e) => e.id)
        : widget.banks.map((e) => e.id);
    final allowed = wallet
        ? widget.wallets
              .where((e) => e.id == destination)
              .expand(
                (e) => e.supportedCurrencies.isEmpty
                    ? [e.currency]
                    : e.supportedCurrencies,
              )
              .toList()
        : widget.banks
              .where((e) => e.id == destination)
              .expand((e) => e.supportedCurrencies)
              .toList();
    return AlertDialog(
      title: BrandSectionTitle(s.createPaymentMethod),
      content: ResponsiveDialogBody(
        child: Form(
          key: form,
          child: ResponsiveFormGrid(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: type,
                decoration: InputDecoration(labelText: s.transferType),
                items: [
                  DropdownMenuItem(
                    value: 'bank_transfer',
                    child: Text(s.bankTransfer),
                  ),
                  DropdownMenuItem(
                    value: 'wallet_transfer',
                    child: Text(s.walletTransfer),
                  ),
                ],
                onChanged: (v) => setState(() {
                  type = v!;
                  destination = null;
                  currency = null;
                }),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                key: ValueKey('method-destination-$type'),
                initialValue: destination,
                isExpanded: true,
                decoration: InputDecoration(labelText: s.destination),
                items: [
                  for (final id in ids)
                    DropdownMenuItem(
                      value: id,
                      child: Text(
                        wallet
                            ? widget.wallets
                                  .firstWhere((e) => e.id == id)
                                  .providerName
                            : widget.banks
                                  .firstWhere((e) => e.id == id)
                                  .bankName,
                      ),
                    ),
                ],
                onChanged: (v) => setState(() {
                  destination = v;
                  currency = null;
                }),
                validator: (v) => v == null ? s.required : null,
              ),
              const SizedBox(height: 16),
              CurrencySelector(
                value: currency,
                allowedCodes: allowed,
                enabled: destination != null,
                label: s.currency,
                onChanged: (v) => setState(() => currency = v),
              ),
              const SizedBox(height: 16),
              GuidedTextField(
                controller: label,
                label: s.label,
                hint: 'اسم طريقة الدفع الظاهر للعميل',
                validator: (v) =>
                    (v?.trim().isEmpty ?? true) ? s.required : null,
              ),
              const SizedBox(height: 16),
              GuidedTextField(
                controller: instructions,
                label: s.instructions,
                hint: 'تعليمات التحويل العامة فقط',
                validator: (v) =>
                    (v?.trim().isEmpty ?? true) ? s.required : null,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.cancel),
        ),
        FilledButton(
          onPressed: () {
            if (!form.currentState!.validate() || currency == null) return;
            Navigator.pop(context, {
              'transferType': type,
              'publicLabel': label.text.trim(),
              'publicInstructions': instructions.text.trim(),
              'currency': currency,
              if (wallet) 'walletAccountId': destination!,
              if (!wallet) 'bankAccountId': destination!,
            });
          },
          child: Text(s.save),
        ),
      ],
    );
  }
}

class _CurrenciesDialog extends ConsumerStatefulWidget {
  const _CurrenciesDialog({
    required this.companyId,
    required this.type,
    required this.id,
    required this.repository,
    required this.title,
  });
  final String companyId, type, id, title;
  final AccountCurrenciesRepository repository;
  @override
  ConsumerState<_CurrenciesDialog> createState() => _CurrenciesDialogState();
}

class _CurrenciesDialogState extends ConsumerState<_CurrenciesDialog> {
  String? currency;
  late Future<List<AccountCurrencySupport>> items;
  bool saving = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  void load() {
    items = widget.repository.list(widget.companyId, widget.type, widget.id);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: BrandSectionTitle('${widget.title} · عملات الحساب'),
    content: ResponsiveDialogBody(
      maxWidth: 420,
      child: FutureBuilder<List<AccountCurrencySupport>>(
        future: items,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const LinearProgressIndicator();
          }
          if (snap.hasError) {
            return TextButton(
              onPressed: () => setState(load),
              child: const Text('إعادة المحاولة'),
            );
          }
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final item in snap.data ?? const <AccountCurrencySupport>[])
                ListTile(
                  title: Text(item.currency),
                  leading: const Icon(Icons.currency_exchange),
                  trailing: IconButton(
                    tooltip: 'إزالة العملة',
                    onPressed: saving
                        ? null
                        : () => change(item.currency, false),
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                ),
              const SizedBox(height: 16),
              CurrencySelector(
                value: currency,
                enabled: !saving,
                onChanged: (v) => setState(() => currency = v),
              ),
            ],
          );
        },
      ),
    ),
    actions: [
      TextButton(
        onPressed: saving ? null : () => Navigator.pop(context),
        child: const Text('إغلاق'),
      ),
      FilledButton(
        onPressed: saving || currency == null
            ? null
            : () => change(currency!, true),
        child: const Text('إضافة العملة'),
      ),
    ],
  );
  Future<void> change(String code, bool active) async {
    setState(() => saving = true);
    try {
      if (active) {
        await widget.repository.add(
          widget.companyId,
          widget.type,
          widget.id,
          code,
        );
      } else {
        await widget.repository.remove(
          widget.companyId,
          widget.type,
          widget.id,
          code,
        );
      }
      if (mounted) {
        setState(() {
          currency = null;
          load();
        });
      }
    } catch (_) {
      if (mounted) {
        await showDialog<void>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('تعذر تعديل العملات'),
            content: const Text(
              'تأكد من دعم حساب الأستاذ للعملة وعدم ارتباطها بطريقة دفع منشورة.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('حسناً'),
              ),
            ],
          ),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }
}
