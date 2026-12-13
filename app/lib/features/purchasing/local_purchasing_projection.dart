import '../../core/database/local_entity_store.dart';
import '../catalog/engine/catalog_stock.dart';
import 'purchase_posting.dart';

/// Read-only projection of the existing local documents, never a parallel store.
class LocalPurchasingProjection {
  LocalPurchasingProjection(this.store, this.company);
  final LocalEntityStore store;
  final String company;
  bool get isLocal {
    final c = store.get('company', company);
    return c?['local_only'] == true || c?['local_only'] == 1;
  }

  List<Map<String, dynamic>> partners() => store
      .list('supplier_partner')
      .where((r) => (r['_company'] ?? r['company_id']) == company)
      .toList();
  List<Map<String, dynamic>> orders() => [
    for (final row in store.list(PurchasePostingEngine.invoiceType))
      if (row['company_id'] == company)
        {
          ...row,
          'order_number': row['id'],
          'local_invoice': true,
          'supplier_name':
              partners()
                  .where((p) => p['id'] == row['supplier_id'])
                  .map((p) => p['display_name'])
                  .firstOrNull ??
              row['supplier_id'],
        },
  ];
  Map<String, dynamic> detail(String id) {
    final row = store.get(PurchasePostingEngine.invoiceType, '$company:$id');
    if (row == null || row['company_id'] != company) {
      throw StateError('purchase_invoice_not_found');
    }
    return {
      ...row,
      'local_invoice': true,
      'order_number': row['id'],
      'supplier_partner_id': row['supplier_id'],
      'lines': [
        for (final line in (row['lines'] as List).whereType<Map>())
          {
            ...line,
            'variant_id': line['product_id'],
            'unit_cost_minor': line['unit_cost'],
          },
      ],
      'returns': [
        for (final r in store.list(PurchasePostingEngine.returnType))
          if (r['company_id'] == company && r['invoice_id'] == id) r,
      ],
    };
  }

  Map<String, dynamic> statement(
    String supplier, {
    String? from,
    String? to,
    String? currency,
  }) {
    final all = store
        .list(PurchasePostingEngine.supplierLedgerType)
        .where(
          (r) =>
              r['company_id'] == company &&
              r['supplier_id'] == supplier &&
              (currency == null ||
                  currency.isEmpty ||
                  r['currency'] == currency),
        )
        .toList();
    all.sort((a, b) {
      final order = '${a['at']}'.compareTo('${b['at']}');
      return order != 0 ? order : '${a['id']}'.compareTo('${b['id']}');
    });
    final codes = all.map((r) => '${r['currency']}').toSet().toList()..sort();
    return {
      'local_only': true,
      'company_id': company,
      'supplier_id': supplier,
      'currencyGroups': [
        for (final code in codes)
          _group(
            all.where((r) => r['currency'] == code).toList(),
            code,
            from,
            to,
          ),
      ],
      'external_reconciliation_accepted': false,
    };
  }

  Map<String, dynamic> _group(
    List<Map<String, dynamic>> rows,
    String code,
    String? from,
    String? to,
  ) {
    var opening = BigInt.zero,
        current = BigInt.zero,
        receipts = BigInt.zero,
        returned = BigInt.zero,
        payments = BigInt.zero,
        ledger = BigInt.zero;
    final differences = <String>[], lines = <Map<String, dynamic>>[];
    final baseCodes = <String>{};
    for (final row in rows) {
      final date = '${row['at']}'.split('T').first;
      if (to != null && to.isNotEmpty && date.compareTo(to) > 0) continue;
      final debit = row['debit'], credit = row['credit'];
      if (debit is! int || credit is! int || debit < 0 || credit < 0) {
        differences.add('invalid_supplier_amount');
        continue;
      }
      final value = BigInt.from(credit) - BigInt.from(debit);
      current += value;
      final journal = store.get(StockBook.journalType, '${row['journal_id']}');
      final baseDebit = row['base_debit'], baseCredit = row['base_credit'];
      final base = '${row['functional_currency'] ?? ''}';
      baseCodes.add(base);
      var control = BigInt.zero;
      var matched =
          row['posting_contract'] == PurchasePostingEngine.contract &&
          journal != null &&
          journal['company_id'] == company &&
          journal['currency'] == base &&
          journal['immutable'] == true &&
          baseDebit is int &&
          baseCredit is int;
      for (final line in (journal?['lines'] as List? ?? []).whereType<Map>()) {
        if (line['account'] == row['account_code'] &&
            line['debit'] is int &&
            line['credit'] is int) {
          control +=
              BigInt.from(line['credit'] as int) -
              BigInt.from(line['debit'] as int);
        }
      }
      if (baseDebit is int && baseCredit is int) {
        matched =
            matched &&
            control == BigInt.from(baseCredit) - BigInt.from(baseDebit);
      }
      ledger += control;
      if (!matched) differences.add('${row['id'] ?? row['invoice_id']}');
      if (from != null && from.isNotEmpty && date.compareTo(from) < 0) {
        opening += value;
        continue;
      }
      receipts += BigInt.from(credit);
      if (row['kind'] == 'settlement' || row['kind'] == 'settlement_foreign') {
        payments += BigInt.from(debit);
      } else {
        returned += BigInt.from(debit);
      }
      lines.add({
        'date': row['at'],
        'journal_id': row['journal_id'],
        'document_debit_minor': debit,
        'document_credit_minor': credit,
        'reference':
            row['monetary_operation_id'] ??
            row['return_id'] ??
            row['invoice_id'],
        'kind':
            row['kind'] ?? (row['return_id'] == null ? 'purchase' : 'return'),
        'base_debit': baseDebit,
        'base_credit': baseCredit,
        'amount': value.toString(),
        'matched': matched,
      });
    }
    if (baseCodes.length > 1 || baseCodes.contains('')) {
      differences.add('functional_currency_history_conflict');
    }
    return {
      'currency': code,
      'functionalCurrency': baseCodes.length == 1 ? baseCodes.single : null,
      'openingBalanceMinor': opening.toString(),
      'currentBalanceMinor': current.toString(),
      'ledgerBalanceMinor': baseCodes.length == 1 && !baseCodes.contains('')
          ? ledger.toString()
          : null,
      'totals': {
        'receiptsMinor': receipts.toString(),
        'returnsMinor': returned.toString(),
        'paymentsMinor': payments.toString(),
      },
      'lines': lines,
      'differences': differences,
      'reconciled': differences.isEmpty,
      'external_reconciliation_accepted': false,
    };
  }
}
