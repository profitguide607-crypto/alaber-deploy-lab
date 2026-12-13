part of 'financial_reports_screen.dart';

// ignore_for_file: invalid_use_of_protected_member

extension on _FinancialReportsScreenState {
  Future<void> _export(String currency) async {
    if (_exporting || _report == null) return;
    final displayed = _report!;
    final companies = List<String>.unmodifiable(_companyIds);
    final actor = ref.read(sessionProvider).asData?.value;
    final db = ref.read(localDatabaseProvider).asData?.value;
    final selected = ref.read(selectedCompanyProvider);
    final view = _viewKey(currency);
    final format = _exportFormat;
    final kind = _kind;
    final period = _pointInTime ? _iso(_asOf) : '${_iso(_from)}_${_iso(_to)}';
    void assertCurrent() {
      if (!mounted ||
          actor == null ||
          db == null ||
          db.isClosed ||
          db.isMaintenanceActive ||
          !identical(ref.read(sessionProvider).asData?.value, actor) ||
          !identical(ref.read(localDatabaseProvider).asData?.value, db) ||
          selected != ref.read(selectedCompanyProvider) ||
          view != _viewKey(currency) ||
          !identical(displayed, _report) ||
          !ref
              .read(financialReportsRepositoryProvider)
              .canExportSnapshot(companies)) {
        throw StateError('report_export_context_changed');
      }
    }

    setState(() => _exporting = true);
    try {
      assertCurrent();
      final snapshot = FinancialReportExport.snapshot(displayed, {
        'kind': kind,
        'companies': companies,
        'companyNames': [
          for (final company
              in ref.read(companiesProvider).asData?.value ??
                  const <StoreCompany>[])
            if (companies.contains(company.id)) company.nameFor(true),
        ],
        'currency': currency,
        'from': _iso(_from),
        'to': _iso(_to),
        'asOf': _iso(_asOf),
        'costCenterId': _costCenterId,
        'customerId': _customerId,
        'exported_at': DateTime.now().toUtc().toIso8601String(),
      });
      final bytes = await FinancialReportExport.encode(format, snapshot);
      assertCurrent();
      if (format == FinancialExportFormat.pdf) {
        if (!mounted) return;
        await showGuardedDocumentPreview(
          context,
          bytes: bytes,
          title: 'التقرير المالي — A4',
          pageFormat: ReferencePrintStyle.reportPageFormat,
          fileName: 'alaber_${kind}_$period.pdf',
          isCurrent: () {
            try {
              assertCurrent();
              return true;
            } catch (_) {
              return false;
            }
          },
        );
        return;
      }
      final saved = await FinancialReportExport.save(
        fileName: 'alaber_${kind}_$period.${format.name}',
        format: format,
        bytes: bytes,
        assertCurrent: assertCurrent,
      );
      if (mounted) {
        showAutoSnack(context, saved
                  ? (context.strings.isArabic
                        ? 'تم حفظ نسخة التقرير بصيغة ${format.name.toUpperCase()}'
                        : 'Report snapshot saved as ${format.name.toUpperCase()}')
                  : context.strings.reportExportCancelled,);
      }
    } catch (_) {
      if (mounted) {
        showAutoSnack(context, context.strings.reportExportError);
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }
}
