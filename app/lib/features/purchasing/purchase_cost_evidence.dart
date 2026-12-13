part of 'purchase_posting.dart';

extension _PurchaseCostEvidence on PurchasePostingEngine {
  /// Verify frozen independent bases against the actual journal on creation
  /// and replay. Never infer an adjustment from an arbitrary journal gap.
  void _verifySavedCostBasis(Map<String, dynamic> row, JournalEntry entry) {
    final snapshot = row['cost_adjustments'];
    if (snapshot == null) return; // Earlier v2 documents are not rewritten.
    if (snapshot is! Map ||
        snapshot['calculation_contract'] != 'independent_purchase_bases_v1') {
      throw StateError('purchase_adjustment_basis_invalid');
    }
    final lines = _lines(row), returned = row['invoice_id'] != null;
    final inventory = _sum(lines, 'inventory_base_minor');
    final tax = _sum(lines, 'tax_base_minor');
    final base = _integer(row['total_base_minor']);
    final original = returned
        ? _sum(lines, 'original_inventory_base_minor')
        : inventory;
    final variance = returned
        ? _signed(BigInt.from(inventory) - BigInt.from(original))
        : 0;
    final rounding = returned
        ? _signed(BigInt.from(original) + BigInt.from(tax) - BigInt.from(base))
        : _signed(
            BigInt.from(base) - BigInt.from(inventory) - BigInt.from(tax),
          );
    if (snapshot['inventory_variance_minor'] != variance ||
        snapshot['rounding_minor'] != rounding ||
        _sum(lines, 'supplier_base_minor') != base ||
        _sum(lines, 'net_minor') != row['subtotal_minor'] ||
        _sum(lines, 'tax_minor') != row['tax_minor'] ||
        BigInt.from(_integer(row['subtotal_minor'])) +
                BigInt.from(_integer(row['tax_minor'])) !=
            BigInt.from(_integer(row['total_minor']))) {
      throw StateError('purchase_adjustment_basis_invalid');
    }
    final expected = <String, List<BigInt>>{},
        actual = <String, List<BigInt>>{};
    void add(
      Map<String, List<BigInt>> target,
      String account,
      int debit,
      int credit,
    ) {
      if (account.isEmpty) {
        throw StateError('purchase_adjustment_basis_invalid');
      }
      final amounts = target.putIfAbsent(
        account,
        () => [BigInt.zero, BigInt.zero],
      );
      amounts[0] += BigInt.from(_integer(debit));
      amounts[1] += BigInt.from(_integer(credit));
    }

    add(
      expected,
      '${row['payment_account']}',
      returned ? base : 0,
      returned ? 0 : base,
    );
    if (inventory > 0) {
      add(
        expected,
        '${row['inventory_account']}',
        returned ? 0 : inventory,
        returned ? inventory : 0,
      );
    }
    if (tax > 0) {
      add(
        expected,
        '${row['input_tax_account']}',
        returned ? 0 : tax,
        returned ? tax : 0,
      );
    }
    final usedAccounts = <String>{};
    for (final purpose in ['inventory_variance', 'rounding']) {
      final amount = snapshot['${purpose}_minor'] as int;
      if (amount == 0) continue;
      final mapping = snapshot[purpose];
      if (mapping is! Map ||
          mapping['purpose'] != purpose ||
          mapping['currency'] != row['functional_currency'] ||
          mapping['revision'] is! int ||
          (mapping['revision'] as int) <= 0 ||
          '${mapping['approved_by'] ?? ''}'.isEmpty ||
          '${mapping['reason'] ?? ''}'.trim().length < 10 ||
          !usedAccounts.add('${mapping['account_id']}')) {
        throw StateError('purchase_adjustment_basis_invalid');
      }
      add(
        expected,
        '${mapping['account_code']}',
        amount > 0 ? amount : 0,
        amount < 0 ? -amount : 0,
      );
    }
    if ((row['cash_evidence'] as Map?)?['return_finance'] == true) {
      _verifyReturnFinance(row, expected);
    } else if (row['cash_evidence'] != null) {
      _verifyDirectCash(row, expected);
    }
    for (final line in entry.lines) {
      add(actual, line.account, line.debit, line.credit);
    }
    if (actual.length != expected.length ||
        expected.keys.any(
          (code) =>
              actual[code] == null ||
              actual[code]![0] != expected[code]![0] ||
              actual[code]![1] != expected[code]![1],
        )) {
      throw StateError('purchase_adjustment_basis_invalid');
    }
  }
}
