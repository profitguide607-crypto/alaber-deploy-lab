import '../../core/widgets/header_tools.dart';
import '../../core/theme/brand_components.dart';
import '../../core/widgets/currency_selector.dart';
import '../../core/widgets/guided_text_field.dart';
import 'payment_account_dialog.dart';
import '../payments/payment_destination_profile_repository.dart';
import '../payments/payment_destination_profile_dialog.dart';
import '../payments/payment_destination_profile.dart';
import '../payments/company_media_upload.dart';
import 'payment_destination_store.dart';
import '../payments/app_launch_connector.dart';
import '../payments/local_payment_service.dart';
import '../catalog/catalog_image_view.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/session/session_providers.dart';
import '../../core/routing/app_preferences.dart';
import '../orders/customer_statement_repository.dart';
import 'bank_accounts_repository.dart';
import 'wallet_accounts_repository.dart';
import 'bank_accounts_strings.dart';
import '../payments/admin_payment_methods_repository.dart';
import 'account_currencies_repository.dart';
import 'package:app/core/widgets/status_snack.dart';

part 'bank_accounts_dialogs.dart';
part 'bank_accounts_methods.dart';
part 'bank_accounts_profile.dart';

class BankAccountsScreen extends ConsumerStatefulWidget {
  const BankAccountsScreen({super.key});
  @override
  ConsumerState<BankAccountsScreen> createState() => _BankAccountsScreenState();
}

class _BankAccountsScreenState extends ConsumerState<BankAccountsScreen> {
  void _refreshState(VoidCallback change) => setState(change);
  String? _companyId;
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final s = BankAccountsStrings(context);
    final session = ref.watch(sessionProvider).asData?.value;
    if (session == null ||
        !session.hasPermissionInAnyCompany('companies:manage')) {
      return Scaffold(
        appBar: AppBar(actions: const [HeaderTools()], title: Text(s.title)),
        body: Center(child: Text(s.error)),
      );
    }
    final companies = ref.watch(statementCompaniesProvider);
    final items = (companies.asData?.value ?? const <StatementCompany>[])
        .where((item) => session.hasPermissionFor(item.id, 'companies:manage'))
        .toList();
    final selected = ref.watch(selectedCompanyProvider);
    final companyId = items.any((item) => item.id == _companyId)
        ? _companyId
        : items.any((item) => item.id == selected)
        ? selected
        : items.firstOrNull?.id;

    return Scaffold(
      appBar: AppBar(
        title: Text(s.title),
        actions: [
          const HeaderTools(),
          if (companyId != null) ...[
            IconButton(
              tooltip: s.create,
              onPressed: _saving ? null : () => _create(companyId, s),
              icon: const Icon(Icons.add_card_outlined),
            ),
            IconButton(
              tooltip: s.createWallet,
              onPressed: _saving ? null : () => _createWallet(companyId, s),
              icon: const Icon(Icons.account_balance_wallet_outlined),
            ),
            IconButton(
              tooltip: s.createPaymentMethod,
              onPressed: _saving
                  ? null
                  : () => _createPaymentMethod(companyId, s),
              icon: const Icon(Icons.payments_outlined),
            ),
          ],
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          companies.when(
            loading: () => const LinearProgressIndicator(),
            error: (_, _) => TextButton(
              onPressed: () => ref.invalidate(statementCompaniesProvider),
              child: Text(s.retry),
            ),
            data: (_) => items.isEmpty
                ? Text(s.noCompany)
                : DropdownButtonFormField<String>(
                    initialValue: companyId,
                    decoration: InputDecoration(labelText: s.company),
                    items: [
                      for (final item in items)
                        DropdownMenuItem(
                          value: item.id,
                          child: Text(
                            '${item.label(s.isArabic)} · ${item.currency}',
                          ),
                        ),
                    ],
                    onChanged: (value) => setState(() => _companyId = value),
                  ),
          ),
          const SizedBox(height: 12),
          if (companyId != null) ...[
            _bankList(companyId, s),
            const SizedBox(height: 20),
            _walletList(companyId, s),
            const SizedBox(height: 20),
            _paymentMethodsList(companyId, s),
          ],
        ],
      ),
    );
  }

  Widget _bankList(String companyId, BankAccountsStrings s) {
    final banks = ref.watch(bankAccountsProvider(companyId));
    return banks.when(
      loading: () => const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: CircularProgressIndicator(),
        ),
      ),
      error: (_, _) => TextButton(
        onPressed: () => ref.invalidate(bankAccountsProvider(companyId)),
        child: Text(s.retry),
      ),
      data: (items) => items.isEmpty
          ? Padding(padding: const EdgeInsets.all(16), child: Text(s.noBanks))
          : Column(
              children: [
                for (final bank in items)
                  Card(
                    child: ListTile(
                      leading: _destinationIcon(
                        bank.iconUrl,
                        bank.appUrl,
                        bank.storeUrl,
                        Icons.account_balance_outlined,
                      ),
                      title: Text('${bank.bankName} ····${bank.accountLast4}'),
                      subtitle: Text(
                        '${bank.nameAr} / ${bank.nameEn}\n${s.ledgers}: ${bank.code} · ${bank.isActive ? s.active : s.inactive}\n${s.currency}: ${bank.supportedCurrencies.join(', ')}',
                      ),
                      isThreeLine: true,
                      onTap: _saving
                          ? null
                          : () => _editProfile(companyId, 'bank', bank.id, s),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Currencies',
                            onPressed: _saving
                                ? null
                                : () => _manageCurrencies(
                                    companyId,
                                    'bank',
                                    bank.id,
                                    s,
                                  ),
                            icon: const Icon(Icons.currency_exchange),
                          ),
                          IconButton(
                            tooltip: bank.isActive ? s.deactivate : s.activate,
                            onPressed: _saving
                                ? null
                                : () => _setActive(
                                    companyId,
                                    bank.id,
                                    !bank.isActive,
                                    s,
                                  ),
                            icon: Icon(
                              bank.isActive
                                  ? Icons.toggle_on
                                  : Icons.toggle_off,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _destinationIcon(
    String icon,
    String app,
    String store,
    IconData fallback,
  ) => IconButton(
    tooltip: 'فتح التطبيق',
    onPressed: app.isEmpty && store.isEmpty
        ? null
        : () async {
            final opened = await AppLaunchConnector.openConfigured(
              appUrl: app,
              storeUrl: store,
            );
            if (!opened && mounted) {
              showAutoSnack(context, 'تعذر فتح التطبيق أو المتجر.');
            }
          },
    icon: icon.isEmpty
        ? Icon(fallback)
        : ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox.square(
              dimension: 36,
              child: CatalogImageView(
                url: icon,
                fit: BoxFit.contain,
                fallback: Icon(fallback),
              ),
            ),
          ),
  );

  Future<void> _create(String companyId, BankAccountsStrings s) async {
    final fields = PaymentAccountDialog(companyId: companyId, wallet: false);
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => fields,
    );
    if (result == null || !mounted) return;
    setState(() => _saving = true);
    try {
      await ref.read(bankAccountsRepositoryProvider).create(companyId, result);
      ref.invalidate(bankAccountsProvider(companyId));
      ref.read(paymentDataRevisionProvider.notifier).changed();
      if (mounted) {
        showAutoSnack(context, s.saved);
      }
    } catch (_) {
      if (mounted) {
        showAutoSnack(context, s.error);
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _setActive(
    String companyId,
    String bankId,
    bool active,
    BankAccountsStrings s,
  ) async {
    setState(() => _saving = true);
    try {
      await ref
          .read(bankAccountsRepositoryProvider)
          .setActive(companyId, bankId, active);
      ref.invalidate(bankAccountsProvider(companyId));
      ref.read(paymentDataRevisionProvider.notifier).changed();
      if (mounted) {
        showAutoSnack(context, s.updated);
      }
    } catch (_) {
      if (mounted) {
        showAutoSnack(context, s.error);
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Widget _walletList(String companyId, BankAccountsStrings s) {
    final wallets = ref.watch(walletAccountsProvider(companyId));
    return wallets.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => TextButton(
        onPressed: () => ref.invalidate(walletAccountsProvider(companyId)),
        child: Text(s.retry),
      ),
      data: (items) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.wallets, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(s.noWallets),
            ),
          for (final wallet in items)
            Card(
              child: ListTile(
                leading: _destinationIcon(
                  wallet.iconUrl,
                  wallet.appUrl,
                  wallet.storeUrl,
                  Icons.account_balance_wallet_outlined,
                ),
                title: Text(
                  '${wallet.providerName} ····${wallet.accountLast4}',
                ),
                subtitle: Text(
                  '${wallet.nameAr} / ${wallet.nameEn}\n${wallet.currency} · ${s.ledgers}: ${wallet.code} · ${wallet.isActive ? s.active : s.inactive}',
                ),
                isThreeLine: true,
                onTap: _saving
                    ? null
                    : () => _editProfile(companyId, 'wallet', wallet.id, s),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Currencies',
                      onPressed: _saving
                          ? null
                          : () => _manageCurrencies(
                              companyId,
                              'wallet',
                              wallet.id,
                              s,
                            ),
                      icon: const Icon(Icons.currency_exchange),
                    ),
                    IconButton(
                      tooltip: wallet.isActive ? s.deactivate : s.activate,
                      onPressed: _saving
                          ? null
                          : () async {
                              setState(() => _saving = true);
                              try {
                                await ref
                                    .read(walletAccountsRepositoryProvider)
                                    .setActive(
                                      companyId,
                                      wallet.id,
                                      !wallet.isActive,
                                    );
                                ref.invalidate(
                                  walletAccountsProvider(companyId),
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
                                if (mounted) setState(() => _saving = false);
                              }
                            },
                      icon: Icon(
                        wallet.isActive ? Icons.toggle_on : Icons.toggle_off,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _createWallet(String companyId, BankAccountsStrings s) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => PaymentAccountDialog(companyId: companyId, wallet: true),
    );
    if (result == null || !mounted) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(walletAccountsRepositoryProvider)
          .create(companyId, result);
      ref.invalidate(walletAccountsProvider(companyId));
      ref.read(paymentDataRevisionProvider.notifier).changed();
      if (mounted) {
        showAutoSnack(context, s.saved);
      }
    } catch (_) {
      if (mounted) {
        showAutoSnack(context, s.error);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _manageCurrencies(
    String companyId,
    String type,
    String id,
    BankAccountsStrings s,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _CurrenciesDialog(
        companyId: companyId,
        type: type,
        id: id,
        repository: ref.read(accountCurrenciesRepositoryProvider),
        title: s.currency,
      ),
    );
    if (mounted) {
      ref.invalidate(bankAccountsProvider(companyId));
      ref.invalidate(walletAccountsProvider(companyId));
      ref.read(paymentDataRevisionProvider.notifier).changed();
    }
  }
}
