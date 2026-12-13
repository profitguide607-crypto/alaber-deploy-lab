import '../../core/database/local_entity_store.dart';
import '../catalog/engine/catalog_stock.dart';
import '../../core/printing/record_print_projection.dart';
import 'report_catalog.dart';
import 'report_dataset.dart';

/// Read adapters over the same persisted records used by the original screens.
/// No second database, mutable reporting cache, sync queue, or business posting.
class ReportRecordReader {
  ReportRecordReader(this.store, this.company);
  final LocalEntityStore store;
  final String company;
  DateTime? date(Map row, Iterable<String> fields) {
    for (final field in fields) {
      final v = row[field];
      final d = v is int
          ? DateTime.fromMillisecondsSinceEpoch(v, isUtc: true)
          : DateTime.tryParse('$v');
      if (d != null) return DateTime.utc(d.year, d.month, d.day);
    }
    return null;
  }

  String money(Object? raw, String currency) =>
      RecordPrintProjection(store, company).money(raw, currency);
  String _name() => RecordPrintProjection(store, company).companyName;
  ReportDataset read(
    ReportDefinition definition,
    DateTime from,
    DateTime to,
    String? currency, {
    String? account,
    String query = '',
  }) {
    if (from.isAfter(to) || definition.financial) {
      throw StateError('report_filter_invalid');
    }
    if (definition.id == 'account-ledger') {
      return ledger(from, to, currency, account, query);
    }
    final spec = definition.source!;
    final rows = <Map<String, String>>[], seen = <String>{};
    var undated = 0;
    for (final type in spec.types) {
      for (final row in store.list(type)) {
        if (!RecordPrintProjection.owned(row, company) ||
            row['deleted'] == true ||
            row['is_deleted'] == true ||
            row['deleted'] == 1) {
          continue;
        }
        if (spec.kind != null &&
            (row['customer_type'] ?? row['kind']) != spec.kind) {
          continue;
        }
        if (spec.activeOnly && [false, 0].contains(row['is_active'])) continue;
        if (definition.id == 'records:services') {
          final variants = row['variants'];
          if (row['item_kind'] != 'service' &&
              row['itemKind'] != 'service' &&
              !(variants is List &&
                  variants.whereType<Map>().any(
                    (v) =>
                        v['itemKind'] == 'service' ||
                        v['item_kind'] == 'service',
                  ))) {
            continue;
          }
        }
        final at = date(row, spec.dates);
        if (at == null && !spec.activeOnly) {
          undated++;
          continue;
        }
        if (at != null && (at.isBefore(from) || at.isAfter(to))) continue;
        final code = '${row['currency'] ?? row['functional_currency'] ?? ''}';
        if (currency != null && code.isNotEmpty && code != currency) continue;
        final id = '${row['id'] ?? ''}';
        if (id.isEmpty || !seen.add('$type:$id')) continue;
        final values = [
          for (final field in spec.fields)
            if (row[field] is String || row[field] is num) '${row[field]}',
        ];
        if (query.trim().isNotEmpty &&
            !values
                .join(' ')
                .toLowerCase()
                .contains(query.trim().toLowerCase())) {
          continue;
        }
        Object? amount;
        for (final key in [
          'total_minor',
          'totalMinor',
          'amount_minor',
          'amountMinor',
        ]) {
          if (row[key] != null) {
            amount = row[key];
            break;
          }
        }
        rows.add({
          'date': at?.toIso8601String().substring(0, 10) ?? '—',
          'reference':
              '${row['invoice_number'] ?? row['order_number'] ?? row['voucher_number'] ?? row['reference'] ?? id}',
          'description': values.join(' · '),
          'status': '${row['status'] ?? ''}',
          'amount': amount == null ? '—' : money(amount, code),
          'currency': code.isEmpty ? '—' : code,
        });
        if (rows.length > 10000) {
          throw StateError('report_more_specific_filter_required');
        }
      }
    }
    rows.sort((a, b) => a['date']!.compareTo(b['date']!));
    return ReportDataset(
      title: definition.title,
      company: _name(),
      from: _iso(from),
      to: _iso(to),
      currency: currency ?? 'كل العملات — دون تجميع',
      rows: rows,
      excludedUndated: undated,
      columns: const [
        ReportColumn('date', 'التاريخ'),
        ReportColumn('reference', 'المرجع'),
        ReportColumn('description', 'البيان'),
        ReportColumn('status', 'الحالة'),
        ReportColumn('amount', 'القيمة'),
        ReportColumn('currency', 'العملة'),
      ],
    );
  }

  ReportDataset ledger(
    DateTime from,
    DateTime to,
    String? currency,
    String? account,
    String query,
  ) {
    if (currency == null || account == null) {
      throw StateError('ledger_account_currency_required');
    }
    final accounts = store
        .list('ledger_account')
        .where(
          (r) =>
              RecordPrintProjection.owned(r, company) &&
              '${r['code']}' == account,
        )
        .toList();
    if (accounts.length != 1) throw StateError('ledger_account_scope_invalid');
    final allowedCodes = <String>{account};
    final all = store
        .list('ledger_account')
        .where((r) => RecordPrintProjection.owned(r, company))
        .toList();
    final ids = <String>{'${accounts.single['id']}'};
    bool changed = true;
    while (changed) {
      changed = false;
      for (final row in all) {
        if (ids.contains('${row['parent_id']}') ||
            allowedCodes.contains('${row['parent_code']}')) {
          if (allowedCodes.add('${row['code']}')) {
            ids.add('${row['id']}');
            changed = true;
          }
        }
      }
    }
    final journals = store
        .list(StockBook.journalType)
        .where(
          (r) =>
              RecordPrintProjection.owned(r, company) &&
              r['currency'] == currency,
        )
        .toList();
    const dates = ['booked_at', 'bookedAt', 'at'];
    journals.sort(
      (a, b) => (date(a, dates) ?? DateTime(9999)).compareTo(
        date(b, dates) ?? DateTime(9999),
      ),
    );
    var balance = BigInt.zero,
        opening = BigInt.zero,
        debit = BigInt.zero,
        credit = BigInt.zero,
        undated = 0;
    final rows = <Map<String, String>>[];
    for (final journal in journals) {
      final at = date(journal, dates);
      if (at == null) {
        undated++;
        continue;
      }
      if (at.isAfter(to)) continue;
      for (final line in (journal['lines'] as List? ?? []).whereType<Map>()) {
        if (!allowedCodes.contains('${line['account']}')) continue;
        final d = RecordPrintProjection.integer(line['debit']),
            c = RecordPrintProjection.integer(line['credit']);
        balance += BigInt.from(d) - BigInt.from(c);
        if (balance.abs() > BigInt.from(9007199254740991)) {
          throw StateError('report_balance_limit');
        }
        if (at.isBefore(from)) {
          opening = balance;
          continue;
        }
        debit += BigInt.from(d);
        credit += BigInt.from(c);
        rows.add({
          'date': _iso(at),
          'reference': '${journal['entry_number'] ?? journal['id']}',
          'description': '${line['memo'] ?? journal['memo'] ?? ''}',
          'debit': money(d, currency),
          'credit': money(c, currency),
          'balance': money(balance.toInt(), currency),
        });
      }
    }
    if (debit > BigInt.from(9007199254740991) ||
        credit > BigInt.from(9007199254740991) ||
        rows.length > 10000) {
      throw StateError('report_balance_limit');
    }
    return ReportDataset(
      title: 'كشف حساب $account — ${accounts.single['name_ar'] ?? ''}',
      company: _name(),
      from: _iso(from),
      to: _iso(to),
      currency: currency,
      excludedUndated: undated,
      note:
          'افتتاحي: ${money(opening.toInt(), currency)} · مدين: ${money(debit.toInt(), currency)} · دائن: ${money(credit.toInt(), currency)} · ختامي: ${money(balance.toInt(), currency)}. لا تحويل للعملات؛ من القيود المحفوظة فقط.',
      columns: const [
        ReportColumn('date', 'التاريخ'),
        ReportColumn('reference', 'المرجع'),
        ReportColumn('description', 'البيان'),
        ReportColumn('debit', 'مدين'),
        ReportColumn('credit', 'دائن'),
        ReportColumn('balance', 'الرصيد'),
      ],
      rows: rows,
    );
  }

  String _iso(DateTime d) => d.toIso8601String().substring(0, 10);
}
