part of 'purchase_posting.dart';

extension _PurchaseCostAdjustments on PurchasePostingEngine {
  int _signed(BigInt value) {
    if (value.abs() > BigInt.from(9007199254740991)) {
      throw StateError('purchase_amount_out_of_range');
    }
    return value.toInt();
  }

  int _allocation(int value, int before, int amount, int total) {
    if (total <= 0 || amount < 0 || before < 0 || before + amount > total) {
      throw StateError('purchase_allocation_basis_invalid');
    }
    final v = BigInt.from(value), d = BigInt.from(total);
    return _safe(
      v * BigInt.from(before + amount) ~/ d - v * BigInt.from(before) ~/ d,
    );
  }

  Map<String, dynamic> _adjustments({
    required String company,
    required String currency,
    required int inventoryVariance,
    required int rounding,
    Map<String, dynamic>? originalRounding,
  }) {
    final policy = LocalCostPolicy(store, company);
    Map<String, dynamic>? roundingAccount;
    if (rounding != 0) {
      if (originalRounding != null) {
        final account = policy.account(
          '${originalRounding['account_id']}',
          'rounding',
          currency,
        );
        if (account['code'] != originalRounding['account_code'] ||
            originalRounding['currency'] != currency ||
            originalRounding['revision'] is! int ||
            '${originalRounding['approved_by'] ?? ''}'.isEmpty) {
          throw StateError('purchase_rounding_history_requires_review');
        }
        roundingAccount = Map<String, dynamic>.from(originalRounding);
      } else {
        roundingAccount = policy.mapping('rounding_account_id', currency);
      }
    }
    final variance = inventoryVariance == 0
        ? null
        : policy.mapping('inventory_variance_account_id', currency);
    if (variance != null &&
        roundingAccount != null &&
        variance['account_id'] == roundingAccount['account_id']) {
      throw StateError('cost_accounts_must_be_distinct');
    }
    return {
      'calculation_contract': 'independent_purchase_bases_v1',
      'inventory_variance_minor': inventoryVariance,
      'rounding_minor': rounding,
      'inventory_variance': ?variance,
      'rounding': ?roundingAccount,
    };
  }

  List<JournalLine> _adjustmentLines(Map<String, dynamic> snapshot) {
    final lines = <JournalLine>[];
    for (final purpose in ['inventory_variance', 'rounding']) {
      final amount = snapshot['${purpose}_minor'];
      if (amount is! int || amount.abs() > 9007199254740991) {
        throw StateError('purchase_adjustment_basis_invalid');
      }
      if (amount == 0) continue;
      final mapping = snapshot[purpose];
      if (mapping is! Map || mapping['account_code'] is! String) {
        throw StateError('dedicated_cost_account_requires_configuration');
      }
      lines.add(
        JournalLine(
          account: mapping['account_code'] as String,
          debit: amount > 0 ? amount : 0,
          credit: amount < 0 ? -amount : 0,
          memo: purpose == 'inventory_variance'
              ? 'فرق تكلفة إخراج المخزون عن أساس المورد الأصلي'
              : 'فرق تحويل/تخصيص مكونات المستند — ليس فرق عملة',
        ),
      );
    }
    return lines;
  }
}
