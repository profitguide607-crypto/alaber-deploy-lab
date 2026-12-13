import '../../core/widgets/header_tools.dart';
import '../customers/collection_membership_prompt.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/session/session_providers.dart';
import '../catalog/catalog_repository.dart';
import '../orders/customer_statement_repository.dart';
import 'bank_accounts_repository.dart';
import 'collection_receipt_dialog.dart';
import 'customer_collections_repository.dart';
import 'customer_collections_strings.dart';
import '../payments/payment_proof_review_panel.dart';
import 'package:app/core/widgets/status_snack.dart';

class CustomerCollectionsScreen extends ConsumerStatefulWidget {
  const CustomerCollectionsScreen({super.key});
  @override
  ConsumerState<CustomerCollectionsScreen> createState() =>
      _CustomerCollectionsScreenState();
}

class _CustomerCollectionsScreenState
    extends ConsumerState<CustomerCollectionsScreen> {
  final _search = TextEditingController();
  String? _companyId;
  String _query = '';
  bool _collecting = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = CustomerCollectionsStrings(context);
    final session = ref.watch(sessionProvider).asData?.value;
    if (session == null ||
        !session.companyRoles.values.any(
          (scope) =>
              scope.permissions.contains('payments:write') &&
              scope.permissions.contains('accounting:read'),
        )) {
      return Scaffold(
        appBar: AppBar(actions: const [HeaderTools()], title: Text(s.title)),
        body: Center(child: Text(s.forbidden)),
      );
    }
    final companies = ref.watch(statementCompaniesProvider);
    final available = (companies.asData?.value ?? const <StatementCompany>[])
        .where(
          (item) =>
              session.companyRoles[item.id]?.permissions.contains(
                    'payments:write',
                  ) ==
                  true &&
              session.companyRoles[item.id]?.permissions.contains(
                    'accounting:read',
                  ) ==
                  true,
        )
        .toList();
    final companyId = available.any((item) => item.id == _companyId)
        ? _companyId
        : available.firstOrNull?.id;
    final currencies =
        ref.watch(currenciesProvider).asData?.value ?? const <CurrencyUnit>[];

    return Scaffold(
      appBar: AppBar(
        title: Text(s.title),
        actions: [
          const HeaderTools(),
          if (companyId != null)
            IconButton(
              tooltip: s.retry,
              onPressed: () => ref.invalidate(
                openInvoicesProvider((companyId: companyId, query: _query)),
              ),
              icon: const Icon(Icons.refresh),
            ),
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
            data: (_) => available.isEmpty
                ? Text(s.noCompany)
                : DropdownButtonFormField<String>(
                    initialValue: companyId,
                    decoration: InputDecoration(labelText: s.company),
                    items: [
                      for (final item in available)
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
          if (companyId != null)
            PaymentProofReviewPanel(
              companyId: companyId,
              onReviewed: () => ref.invalidate(
                openInvoicesProvider((companyId: companyId, query: _query)),
              ),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    labelText: s.search,
                    suffixIcon: IconButton(
                      tooltip: s.find,
                      onPressed: () =>
                          setState(() => _query = _search.text.trim()),
                      icon: const Icon(Icons.search),
                    ),
                  ),
                  onSubmitted: (value) => setState(() => _query = value.trim()),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (companyId != null) _invoiceList(companyId, s, currencies),
        ],
      ),
    );
  }

  Widget _invoiceList(
    String companyId,
    CustomerCollectionsStrings s,
    List<CurrencyUnit> currencies,
  ) {
    final invoices = ref.watch(
      openInvoicesProvider((companyId: companyId, query: _query)),
    );
    return invoices.when(
      loading: () => const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: CircularProgressIndicator(),
        ),
      ),
      error: (_, _) => TextButton(
        onPressed: () => ref.invalidate(
          openInvoicesProvider((companyId: companyId, query: _query)),
        ),
        child: Text(s.retry),
      ),
      data: (items) => items.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(18),
              child: Text(s.noInvoices),
            )
          : Column(
              children: [
                for (final invoice in items)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${invoice.invoiceNumber} · ${invoice.customerName}',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          if (invoice.localPendingReceipt)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.sync_problem_rounded,
                                    size: 17,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .tertiary,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(child: Text(s.pendingOffline)),
                                ],
                              ),
                            ),
                          const SizedBox(height: 4),
                          Text('${s.order}: ${invoice.orderNumber}'),
                          Text(
                            '${s.paid}: ${_money(invoice.paidMinor, invoice.currency, currencies)}',
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${s.outstanding}: ${_money(invoice.outstandingMinor, invoice.currency, currencies)}',
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilledButton.icon(
                                onPressed: _collecting
                                    ? null
                                    : () => _collect(
                                        companyId,
                                        invoice,
                                        currencies,
                                        s,
                                      ),
                                icon: const Icon(
                                  Icons.payments_outlined,
                                  size: 18,
                                ),
                                label: Text(s.collect),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  String _money(int amount, String currency, List<CurrencyUnit> currencies) {
    for (final unit in currencies) {
      if (unit.code == currency) return unit.format(amount);
    }
    return CustomerCollectionsStrings(context).minorAmount(amount, currency);
  }

  Future<void> _collect(
    String companyId,
    OpenSalesInvoice invoice,
    List<CurrencyUnit> currencies,
    CustomerCollectionsStrings s,
  ) async {
    final unit = currencies
        .where((item) => item.code == invoice.currency)
        .firstOrNull;
    if (unit == null) {
      showAutoSnack(context, s.error);
      return;
    }
    setState(() => _collecting = true);
    try {
      List<BankLedgerAccount> banks;
      try {
        banks = await ref.read(bankAccountsProvider(companyId).future);
      } catch (_) {
        banks = const [];
      }
      if (!mounted) return;
      final result = await showDialog<Map<String, dynamic>>(
        context: context,
        barrierDismissible: false,
        builder: (_) => CollectionReceiptDialog(
          companyId: companyId,
          invoice: invoice,
          currency: unit,
          banks: banks.where((bank) => bank.isActive).toList(),
          strings: s,
        ),
      );
      if (result == null || !mounted) return;
      ref.invalidate(
        openInvoicesProvider((companyId: companyId, query: _query)),
      );
      await promptMembershipAfterCollection(context, ref, companyId: companyId, invoiceOrderReference: invoice.id, receipt: result);
      if (!mounted) return;
      final number = result['receipt_number']?.toString() ?? '';
      showAutoSnack(context, result['local_pending'] == true
                ? s.pendingOffline
                : (number.isEmpty ? s.saved : '${s.saved}: $number'),);
    } catch (_) {
      if (mounted) {
        showAutoSnack(context, s.error);
      }
    } finally {
      if (mounted) {
        setState(() => _collecting = false);
      }
    }
  }
}
