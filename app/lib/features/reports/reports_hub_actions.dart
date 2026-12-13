part of 'reports_hub_screen.dart';

extension _ReportsHubActions on _ReportsHubState {
  Future<void> _load(ReportFilter filter) async {
    final actor = ref.read(sessionProvider).asData?.value,
        db = ref.read(localDatabaseProvider).asData?.value;
    final network = ref.read(networkSettingsProvider),
        selected = ref.read(selectedCompanyProvider);
    final generation = ++_generation;
    bool current() =>
        mounted &&
        generation == _generation &&
        identical(actor, ref.read(sessionProvider).asData?.value) &&
        identical(db, ref.read(localDatabaseProvider).asData?.value) &&
        identical(network, ref.read(networkSettingsProvider)) &&
        selected == ref.read(selectedCompanyProvider) &&
        _allowed(filter);
    _update(() {
      _filter = filter;
      _loading = true;
      _error = null;
      _data = null;
    });
    try {
      if (db == null || !current()) throw StateError('report_context_changed');
      final definition = reportDefinition(filter.kind),
          store = LocalEntityStore(db);
      ReportDataset data;
      if (definition.financial) {
        final currency = filter.currency;
        if (currency == null) throw StateError('report_currency_required');
        final source = await ref
            .read(financialReportsRepositoryProvider)
            .report(
              kind: definition.id,
              companyIds: [filter.company],
              reportCurrency: currency,
              from: _iso(filter.from),
              to: _iso(filter.to),
              asOf: _iso(filter.to),
            );
        if (!current()) return;
        final values = ReportRecordReader(store, filter.company);
        Object? normalize(Object? value, [String key = '']) {
          if (value is Map) {
            return {
              for (final e in value.entries)
                '${e.key}': normalize(e.value, '${e.key}'),
            };
          }
          if (value is List) return [for (final v in value) normalize(v, key)];
          if ((key.endsWith('Minor') || key.endsWith('_minor')) &&
              value != null) {
            return values.money(value, currency);
          }
          return value;
        }

        final rows = <Map<String, String>>[], columns = <String>{};
        for (final row in (source['rows'] as List? ?? []).whereType<Map>()) {
          final item = {
            for (final field in FinancialReportPrint.fields(
              normalize(row) as Map,
              currency,
            ))
              field.$1: field.$2,
          };
          columns.addAll(item.keys);
          rows.add(item);
        }
        if (columns.isEmpty) columns.add('البيان');
        if (columns.length > 12) throw StateError('report_layout_limit');
        final totals = [
          for (final f in FinancialReportPrint.fields(
            normalize(source['totals'] ?? {}) as Map,
            currency,
          ))
            '${f.$1}: ${f.$2}',
        ].join(' · ');
        data = ReportDataset(
          title: definition.title,
          company: valuesCompany(store, filter.company),
          from: _iso(filter.from),
          to: _iso(filter.to),
          currency: currency,
          columns: [for (final key in columns) ReportColumn(key, key)],
          rows: rows,
          note:
              '$totals. المصدر: ${source['dataFreshness'] ?? 'لم تؤكد الحداثة'}. لا تحويل عملات؛ ليست مصادقة خارجية.',
        );
      } else {
        data = ReportRecordReader(store, filter.company).read(
          definition,
          filter.from,
          filter.to,
          filter.currency,
          account: filter.account,
          query: filter.query,
        );
      }
      if (current()) {
        _update(() {
          _data = data;
          _actor = actor;
          _database = db;
          _network = network;
          _selected = selected;
        });
      }
    } catch (_) {
      if (current()) {
        _update(
          () => _error = 'تعذر عرض التقرير. تحقق من الصلاحيات والعملة والفترة والبيانات المتاحة محليًا.',
        );
      }
    } finally {
      if (mounted && generation == _generation) _update(() => _loading = false);
    }
  }

  String valuesCompany(LocalEntityStore store, String company) =>
      RecordPrintProjection(store, company).companyName;
  Future<void> _export() async {
    final data = _data, filter = _filter;
    if (data == null || filter == null || _exporting) return;
    final pinned = pinDocumentRead(ref, () => mounted);
    bool current() =>
        pinned() &&
        identical(_data, data) &&
        _filter?.signature == filter.signature &&
        _allowed(filter);
    final format = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (c) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: IconButton(
                tooltip: 'إغلاق',
                onPressed: () => Navigator.pop(c),
                icon: const Icon(Icons.close),
              ),
            ),
            const Text('تصدير كـ', style: TextStyle(fontSize: 20)),
            const SizedBox(height: 16),
            for (final item in const [
              ('pdf', 'تصدير إلى ملف PDF', Icons.picture_as_pdf_outlined),
              ('xlsx', 'تصدير إلى ملف Excel', Icons.table_chart_outlined),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => Navigator.pop(c, item.$1),
                    icon: Icon(item.$3),
                    label: Text(item.$2),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    if (!mounted || format == null || !current()) return;
    _update(() => _exporting = true);
    try {
      if (format == 'pdf') {
        final bytes = await ReportTableExport.pdf(data);
        if (!mounted || !current()) return;
        await showGuardedDocumentPreview(
          context,
          bytes: bytes,
          title: data.title,
          fileName: 'report-${filter.kind}.pdf',
          pageFormat: ReferencePrintStyle.reportPageFormat,
          isCurrent: current,
        );
      } else {
        final bytes = await ReportTableExport.excel(data);
        if (!mounted || !current()) return;
        final box = context.findRenderObject() as RenderBox?;
        final result = await const PlatformDocumentOutput().saveFile(
          bytes,
          'report.xlsx',
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          'xlsx',
          () {
            if (!current()) throw StateError('report_context_changed');
          },
          origin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        );
        if (mounted) {
          showAutoSnack(context, result == DocumentOutputResult.completed
                    ? 'تم تصدير الملف.'
                    : result == DocumentOutputResult.cancelled
                    ? 'أُلغي التصدير.'
                    : 'تم تسليم التصدير للنظام؛ لم يُؤكد حفظ الملف.',);
        }
      }
    } catch (_) {
      if (mounted) {
        showAutoSnack(context, 'تعذر التصدير. تحقق من الصلاحيات وحاول مجددًا.');
      }
    } finally {
      if (mounted) _update(() => _exporting = false);
    }
  }
}
