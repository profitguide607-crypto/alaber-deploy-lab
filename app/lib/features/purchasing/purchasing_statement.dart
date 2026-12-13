part of 'purchasing_screen.dart';

class _StatementView extends StatelessWidget {
  const _StatementView({required this.statement});
  final Map<String, dynamic> statement;
  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    if (statement['currencyGroups'] is List) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'كشف محلي بحسب عملة المستند. مطابقة القيود أدناه داخلية؛ لا تعادل مصالحة مستقلة أو كشف مزود.',
          ),
          for (final group
              in (statement['currencyGroups'] as List).whereType<Map>()) ...[
            Text(
              'عملة المستند: ${group['currency']} · '
              'عملة الدفتر: ${group['functionalCurrency'] ?? 'غير مثبتة'}',
            ),
            _StatementView(statement: Map<String, dynamic>.from(group)),
          ],
        ],
      );
    }
    final totals =
        (statement['totals'] as Map?)?.cast<String, dynamic>() ??
        const <String, dynamic>{};
    final lines = (statement['lines'] as List? ?? const [])
        .whereType<Map>()
        .map((row) => row.cast<String, dynamic>())
        .toList();
    final differences = (statement['differences'] as List? ?? const []).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'المبالغ بوحدات صغرى: المستند ${statement['currency'] ?? ''}؛ '
          'دفتر الأستاذ ${statement['functionalCurrency'] ?? ''}. لا تُجمع العملتان.',
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              spacing: 20,
              runSpacing: 12,
              children: [
                _Metric(s.openingBalance, statement['openingBalanceMinor']),
                _Metric(s.currentBalance, statement['currentBalanceMinor']),
                _Metric(s.ledgerBalance, statement['ledgerBalanceMinor']),
                _Metric(s.receipts, totals['receiptsMinor']),
                _Metric(s.returns, totals['returnsMinor']),
                _Metric(s.payments, totals['paymentsMinor']),
              ],
            ),
          ),
        ),
        ListTile(
          leading: Icon(
            statement['reconciled'] == true
                ? Icons.verified
                : Icons.warning_amber,
            color: statement['reconciled'] == true
                ? Colors.green
                : Colors.orange,
          ),
          title: Text(
            statement['reconciled'] == true
                ? s.reconciled
                : s.reconciliationDifferences(differences),
          ),
        ),
        for (final line in lines)
          ListTile(
            dense: true,
            title: Text('${line['date'] ?? ''} · ${line['reference'] ?? ''}'),
            subtitle: Text(
              '${line['kind'] ?? ''} · ${line['matched'] == true ? s.matched : s.unmatched}\n'
              'القيد ${line['journal_id'] ?? ''} · دفترية مدين ${line['base_debit'] ?? 0} '
              'دائن ${line['base_credit'] ?? 0}',
            ),
            trailing: Text('${line['amount'] ?? 0}'),
          ),
      ],
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.value);
  final String label;
  final dynamic value;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: Theme.of(context).textTheme.labelMedium),
      Text(
        '${value ?? 0}',
        style: Theme.of(context).textTheme.titleMedium
            ?.copyWith(fontWeight: FontWeight.bold),
      ),
    ],
  );
}

DocumentSnapshot _supplierPrint(
  LocalEntityStore store,
  String company,
  String supplier,
  Map<String, dynamic> data,
) {
  final projection = RecordPrintProjection(store, company);
  final raw = data['currencyGroups'] is List
      ? data['currencyGroups'] as List
      : [data];
  final groups = raw.whereType<Map>().toList();
  String amount(Object? value, String currency) {
    if (value is int) return projection.money(value, currency);
    if (value is! String || !RegExp(r'^-?(0|[1-9][0-9]*)$').hasMatch(value)) {
      throw StateError('supplier_statement_amount_invalid');
    }
    final parsed = BigInt.parse(value);
    if (parsed.abs() > BigInt.from(9007199254740991)) {
      throw StateError('supplier_statement_amount_limit');
    }
    return projection.money(parsed.toInt(), currency);
  }

  if (groups.isEmpty || groups.any((g) => g['currency'] is! String)) {
    throw StateError('supplier_statement_currency_required');
  }
  return DocumentSnapshot(
    title: 'كشف حساب مورد',
    companyName: projection.companyName,
    identity: supplier,
    report: true,
    fields: [('المورد', supplier)],
    sections: [
      for (final group in groups)
        (
          'عملة المستند: ${group['currency']}',
          [
            (
              'الرصيد الافتتاحي',
              amount(group['openingBalanceMinor'], '${group['currency']}'),
            ),
            (
              'الرصيد الحالي',
              amount(group['currentBalanceMinor'], '${group['currency']}'),
            ),
            for (final line
                in (group['lines'] as List? ?? []).whereType<Map>()) ...[
              (
                'التاريخ / المرجع',
                '${line['date'] ?? ''} / ${line['reference'] ?? ''}',
              ),
              (
                'مدين',
                amount(
                  line['document_debit_minor'] ?? line['debit_minor'],
                  '${group['currency']}',
                ),
              ),
              (
                'دائن',
                amount(
                  line['document_credit_minor'] ?? line['credit_minor'],
                  '${group['currency']}',
                ),
              ),
            ],
          ],
        ),
    ],
    notice:
        'نسخة من كشف المورد المعروض؛ لكل عملة قسم مستقل ولا تُجمع العملات. '
        'المطابقة الداخلية ليست مصادقة مستقلة من المورد أو البنك.',
  );
}

extension _SupplierStatementLoading on _PurchasingScreenState {
  Future<void> _loadStatement(String companyId, String supplierId) async {
    final generation = ++_statementGeneration;
    final actor = ref.read(sessionProvider).asData?.value;
    bool current() =>
        mounted &&
        generation == _statementGeneration &&
        ref.read(selectedCompanyProvider) == companyId &&
        _supplierId == supplierId &&
        identical(actor, ref.read(sessionProvider).asData?.value);
    _updateStatement(() {
      _loadingStatement = true;
      _statement = null;
    });
    try {
      final result = await ref
          .read(purchasingRepositoryProvider)
          .statement(
            companyId: companyId,
            supplierId: supplierId,
            from: DateTime.now()
                .toUtc()
                .subtract(const Duration(days: 365))
                .toIso8601String()
                .substring(0, 10),
            to: DateTime.now().toUtc().toIso8601String().substring(0, 10),
          );
      if (mounted && current()) _updateStatement(() => _statement = result);
    } catch (_) {
      if (mounted && current()) {
        showAutoSnack(context, context.strings.networkError);
      }
    } finally {
      if (mounted && current()) {
        _updateStatement(() => _loadingStatement = false);
      }
    }
  }
}
