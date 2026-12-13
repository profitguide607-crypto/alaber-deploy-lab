part of 'bank_accounts_screen.dart';

extension _BankMethods on _BankAccountsScreenState {
  Widget _paymentMethodsList(String companyId, BankAccountsStrings s) {
    final methods = ref.watch(adminPaymentMethodsProvider(companyId));
    return methods.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => TextButton(
        onPressed: () => ref.invalidate(adminPaymentMethodsProvider(companyId)),
        child: Text(s.retry),
      ),
      data: (items) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            s.paymentMethods,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(s.noPaymentMethods),
            ),
          for (final method in items)
            Card(
              child: ListTile(
                leading: Icon(
                  method.transferType == 'wallet_transfer'
                      ? Icons.account_balance_wallet_outlined
                      : Icons.account_balance_outlined,
                ),
                title: Text(method.label),
                subtitle: Text(
                  '${method.transferType == 'wallet_transfer' ? s.walletTransfer : s.bankTransfer} · ${method.currency}\n${s.destination}: ${method.destinationName} ····${method.last4}',
                ),
                isThreeLine: true,
                trailing: IconButton(
                  tooltip: method.isActive ? s.deactivate : s.activate,
                  onPressed: _saving
                      ? null
                      : () async {
                          _refreshState(() => _saving = true);
                          try {
                            await ref
                                .read(adminPaymentMethodsRepositoryProvider)
                                .setActive(
                                  companyId,
                                  method.id,
                                  !method.isActive,
                                );
                            ref.invalidate(
                              adminPaymentMethodsProvider(companyId),
                            );
                            ref
                                .read(paymentDataRevisionProvider.notifier)
                                .changed();
                            if (mounted) {
                              showAutoSnack(context, s.updated);
                            }
                          } catch (_) {
                            if (mounted) {
                              showAutoSnack(context, s.error);
                            }
                          } finally {
                            if (mounted) _refreshState(() => _saving = false);
                          }
                        },
                  icon: Icon(
                    method.isActive ? Icons.toggle_on : Icons.toggle_off,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _createPaymentMethod(
    String companyId,
    BankAccountsStrings s,
  ) async {
    final actor = ref.read(sessionProvider).asData?.value;
    final banks = (await ref.read(bankAccountsProvider(companyId).future))
        .where((b) => b.isActive)
        .toList();
    final wallets = (await ref.read(walletAccountsProvider(companyId).future))
        .where((w) => w.isActive)
        .toList();
    if (!mounted) return;
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) =>
          _PaymentMethodFields(s: s, banks: banks, wallets: wallets),
    );
    if (result == null ||
        !mounted ||
        !identical(actor, ref.read(sessionProvider).asData?.value)) {
      return;
    }
    _refreshState(() => _saving = true);
    try {
      await ref
          .read(adminPaymentMethodsRepositoryProvider)
          .create(companyId, result);
      ref.invalidate(adminPaymentMethodsProvider(companyId));
      ref.read(paymentDataRevisionProvider.notifier).changed();
      if (mounted) {
        showAutoSnack(context, s.saved);
      }
    } catch (_) {
      if (mounted) {
        showAutoSnack(context, s.error);
      }
    } finally {
      if (mounted) _refreshState(() => _saving = false);
    }
  }
}
