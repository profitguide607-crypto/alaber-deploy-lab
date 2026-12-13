/// Local journal boundary only. Server posting/period locks remain authoritative
/// for service companies. A copied closed period is never silently ignored.
class LocalJournalPeriod {
  static void assertOpen(
    Iterable<Map<String, dynamic>> Function(String) list,
    Object payload,
  ) {
    if (payload is! Map) throw StateError('journal_period_evidence_required');
    final company = '${payload['company_id'] ?? ''}';
    final at = DateTime.tryParse('${payload['booked_at']}')?.toUtc();
    if (company.isEmpty || at == null) {
      throw StateError('journal_period_evidence_required');
    }
    final day = at.toIso8601String().substring(0, 10);
    for (final type in ['fiscal_period', 'local_fiscal_period']) {
      for (final row in list(type)) {
        if ((row['company_id'] ?? row['_company']) != company) continue;
        final from = '${row['starts_on'] ?? row['startsOn'] ?? ''}';
        final to = '${row['ends_on'] ?? row['endsOn'] ?? ''}';
        if (!_date(from) ||
            !_date(to) ||
            from.compareTo(to) > 0 ||
            !['open', 'closed'].contains(row['status'])) {
          throw StateError('journal_period_evidence_required');
        }
        if (row['status'] == 'closed' &&
            day.compareTo(from) >= 0 &&
            day.compareTo(to) <= 0) {
          throw StateError('accounting_period_closed');
        }
      }
    }
  }

  static bool _date(String value) =>
      RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value) &&
      DateTime.tryParse(value)?.toIso8601String().substring(0, 10) == value;
}
