import '../../core/database/local_entity_store.dart';
import '../accounting/local_sales_tax.dart';
import '../accounting/default_chart_of_accounts.dart';
import '../catalog/engine/catalog_stock.dart';

/// Read-only; caller authorizes every company inside the existing repository fence.
/// Tax uses recognition journal dates, NOT order placement or collection dates.
class LocalSalesTaxReport {
  LocalSalesTaxReport(this.store);
  final LocalEntityStore store;
  int _exact(BigInt value) {
    if (value.abs() > BigInt.from(9007199254740991)) {
      throw StateError('tax_report_amount_out_of_range');
    }
    return value.toInt();
  }

  int _add(int a, int b) => _exact(BigInt.from(a) + BigInt.from(b));
  int _amount(Object? value) {
    if (value is! int) throw StateError('tax_report_amount_invalid');
    return _exact(BigInt.from(value));
  }

  void _requireJournal(String id, String company, String currency) {
    final entry = store.get(StockBook.journalType, id);
    if (entry == null ||
        entry['company_id'] != company ||
        entry['currency'] != currency) {
      throw StateError('tax_report_document_journal_missing_or_mismatched');
    }
  }

  Map<String, dynamic> report(
    List<String> companies,
    String currency,
    DateTime start,
    DateTime end,
  ) {
    if (companies.isEmpty ||
        companies.length > 20 ||
        companies.toSet().length != companies.length ||
        !RegExp(r'^[A-Z]{3}$').hasMatch(currency)) {
      throw StateError('report_scope_and_currency_required');
    }
    final rows = <Map<String, dynamic>>[], contexts = <Map<String, dynamic>>[];
    var expectedTax = 0,
        ledgerTax = 0,
        net = 0,
        discount = 0,
        unclassified = 0,
        reviewCount = 0;
    for (final company in companies) {
      final owner = store.get('company', company);
      if (owner == null ||
          (owner['local_only'] != true && owner['local_only'] != 1)) {
        throw StateError('mixed_local_online_report');
      }
      if ((owner['functional_currency'] ?? owner['currency']) != currency) {
        throw StateError('tax_report_functional_currency_required');
      }
      final code = owner['code'] ?? company;
      contexts.add({
        'companyId': company,
        'companyCode': code,
        'functionalCurrency': currency,
      });
      final documents = <String, Map<String, dynamic>>{};
      final taxCodes = <String>{};
      for (final a
          in store
              .list('ledger_account')
              .where(
                (r) =>
                    r['_company'] == company &&
                    (r['role'] == ChartRole.taxSales ||
                        r['system_key'] == 'tax:output'),
              )) {
        taxCodes.add('${a['code']}');
      }
      for (final rule
          in store
              .list('local_sales_tax_rule')
              .where((r) => r['_company'] == company)) {
        final account = store.get(
          'ledger_account',
          '${rule['output_account_id']}',
        );
        if (account != null && account['_company'] == company) {
          taxCodes.add('${account['code']}');
        }
      }
      for (final bill
          in store
              .list('local_sales_invoice')
              .where((r) => r['company_id'] == company)) {
        final q = LocalSalesTax.snapshot(bill);
        final tax = q == null
            ? _amount(bill['tax_minor'] ?? 0)
            : _amount(q['tax_minor']);
        final order = '${bill['order_id']}';
        if (order.isEmpty || order == 'null') {
          throw StateError('tax_report_document_scope_invalid');
        }
        if (q?['tax_account_code'] != null) {
          taxCodes.add('${q!['tax_account_code']}');
        }
        final doc = <String, dynamic>{
          'id': bill['id'],
          'number': bill['invoice_number'] ?? order,
          'kind': 'invoice',
          'net': _add(
            _amount(bill['net_products_minor'] ?? bill['subtotal_minor']),
            _amount(
              bill['net_delivery_minor'] ?? bill['delivery_fee_minor'] ?? 0,
            ),
          ),
          'discount': _amount(
            q?['discount_minor'] ?? bill['discount_minor'] ?? 0,
          ),
          'tax': tax,
          'review':
              q == null &&
              (tax > 0 || _amount(bill['discount_minor'] ?? 0) != 0),
        };
        final awaiting =
            bill['recognition_policy'] == 'on_receipt_v1' &&
            bill['recognized_at'] == null;
        if (!awaiting) {
          _requireJournal('sale:$company:$order', company, currency);
        }
        if (bill['status'] == 'void' &&
            store.get(StockBook.journalType, 'sale:$company:$order') != null) {
          _requireJournal('void:$company:$order', company, currency);
        }
        documents['sale:$company:$order'] = doc;
        documents['void:$company:$order'] = {
          ...doc,
          'kind': 'reversal',
          'net': -(doc['net'] as int),
          'discount': -(doc['discount'] as int),
          'tax': -tax,
        };
      }
      for (final r
          in store
              .list('sales_return')
              .where(
                (r) => r['company_id'] == company && r['status'] == 'posted',
              )) {
        final tax = _amount(r['tax_minor'] ?? 0);
        if (r['tax_account_code'] != null) {
          taxCodes.add('${r['tax_account_code']}');
        }
        final amount = _amount(r['amount_minor']);
        final returnNet = _add(
          _amount(r['subtotal_minor']),
          _amount(r['delivery_minor']),
        );
        _requireJournal('return:$company:${r['id']}', company, currency);
        documents['return:$company:${r['id']}'] = {
          'id': r['id'],
          'number': r['id'],
          'kind': 'return',
          'net': -returnNet,
          'discount': 0,
          'tax': -tax,
          'review': _add(returnNet, tax) != amount,
        };
      }
      final entries =
          store
              .list(StockBook.journalType)
              .where((e) => e['company_id'] == company)
              .toList()
            ..sort(
              (a, b) => '${a['booked_at']}:${a['id']}'.compareTo(
                '${b['booked_at']}:${b['id']}',
              ),
            );
      for (final e in entries) {
        final at = DateTime.tryParse('${e['booked_at']}');
        if (at == null) throw StateError('tax_report_journal_date_invalid');
        if (at.isBefore(start) || !at.isBefore(end)) continue;
        final taxLines = (e['lines'] as List).whereType<Map>().where(
          (l) => taxCodes.contains(l['account']),
        );
        final known = documents['${e['id']}'];
        if (known == null && taxLines.isEmpty) continue;
        if (e['currency'] != currency) {
          throw StateError('tax_report_functional_currency_required');
        }
        var actual = 0;
        for (final l in taxLines) {
          if (_amount(l['debit']) < 0 ||
              _amount(l['credit']) < 0 ||
              (_amount(l['debit']) > 0 && _amount(l['credit']) > 0)) {
            throw StateError('tax_report_journal_line_invalid');
          }
          actual = _add(
            actual,
            _add(_amount(l['credit']), -_amount(l['debit'])),
          );
        }
        final doc =
            known ??
            <String, dynamic>{
              'id': e['id'],
              'number': e['id'],
              'kind': 'unclassified',
              'net': 0,
              'discount': 0,
              'tax': 0,
              'review': true,
            };
        if (known == null) unclassified++;
        if (doc['review'] == true) reviewCount++;
        final difference = _add(actual, -(doc['tax'] as int));
        rows.add({
          'companyId': company,
          'code': doc['number'],
          'nameAr': code,
          'nameEn': code,
          'documentId': doc['id'],
          'entryId': e['id'],
          'occurredAt': e['booked_at'],
          'documentType': doc['kind'],
          'currency': currency,
          'netSalesMinor': doc['net'],
          'discountMinor': doc['discount'],
          'expectedTaxMinor': doc['tax'],
          'ledgerTaxMinor': actual,
          'reconciliationDifferenceMinor': difference,
          'reviewRequired': doc['review'],
          'reconciled': doc['review'] != true && difference == 0,
        });
        expectedTax = _add(expectedTax, doc['tax'] as int);
        ledgerTax = _add(ledgerTax, actual);
        net = _add(net, doc['net'] as int);
        discount = _add(discount, doc['discount'] as int);
      }
    }
    return {
      'from': start.toIso8601String().substring(0, 10),
      'to': end
          .subtract(const Duration(days: 1))
          .toIso8601String()
          .substring(0, 10),
      'reportCurrency': currency,
      'source': 'posted_tax_ledger_and_immutable_documents',
      'basis': 'recognition_journal_date',
      'statutoryFiling': false,
      'acceptanceCertified': false,
      'hasActivity': rows.isNotEmpty,
      'scope': 'company_wide',
      'rows': rows,
      'companies': contexts,
      'totals': {
        'netSalesMinor': net,
        'discountMinor': discount,
        'expectedTaxMinor': expectedTax,
        'ledgerTaxMinor': ledgerTax,
        'reconciliationDifferenceMinor': _add(ledgerTax, -expectedTax),
        'unclassifiedEntries': unclassified,
        'reviewRequiredEntries': reviewCount,
        'reconciled': rows.every((r) => r['reconciled'] == true),
      },
    };
  }
}
