class ReportColumn {
  const ReportColumn(this.key, this.title);
  final String key, title;
}

class ReportDataset {
  ReportDataset({
    required this.title,
    required this.company,
    required this.from,
    required this.to,
    required this.currency,
    required List<ReportColumn> columns,
    required List<Map<String, String>> rows,
    this.note = 'تقرير مرحّل.',
    this.excludedUndated = 0,
  }) : columns = List.unmodifiable(columns),
       rows = List.unmodifiable(
         rows.map((r) => Map<String, String>.unmodifiable(r)),
       );
  final String title, company, from, to, currency, note;
  final int excludedUndated;
  final List<ReportColumn> columns;
  final List<Map<String, String>> rows;
}
