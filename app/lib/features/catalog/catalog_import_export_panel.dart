part of 'catalog_import_export.dart';

class CatalogImportExportPanel extends ConsumerStatefulWidget {
  const CatalogImportExportPanel({
    required this.companyId,
    required this.repository,
    required this.onChanged,
    this.onBusyChanged,
    this.enabled = true,
    super.key,
  });
  final String companyId;
  final CatalogAdminRepository repository;
  final VoidCallback onChanged;
  final ValueChanged<bool>? onBusyChanged;
  final bool enabled;

  @override
  ConsumerState<CatalogImportExportPanel> createState() =>
      _CatalogImportExportPanelState();
}

class _CatalogImportExportPanelState
    extends ConsumerState<CatalogImportExportPanel> {
  bool _busy = false;

  final _batch = CatalogBatchImport();
  String? _notice;

  Future<void> _import() async {
    if (!widget.enabled || _busy || _batch.blocked) return;
    final company = widget.companyId, repository = widget.repository;
    final pinned = pinMetadataContext(ref, company);
    bool current() =>
        mounted &&
        pinned() &&
        widget.companyId == company &&
        identical(widget.repository, repository);
    if (!current()) return;
    setState(() {
      _busy = true;
      _notice = null;
    });
    widget.onBusyChanged?.call(true);
    try {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(label: 'Excel / CSV', extensions: ['xlsx', 'csv']),
        ],
      );
      if (file == null) return;
      if (!current()) throw StateError('catalogue_import_context_changed');
      if (await file.length() > 16 * 1024 * 1024) {
        throw const FormatException('Import file too large');
      }
      final bytes = await file.readAsBytes();
      if (!current()) throw StateError('catalogue_import_context_changed');
      final rows = file.name.toLowerCase().endsWith('.csv')
          ? CatalogCsvCodec.decode(utf8.decode(bytes))
          : await CatalogSpreadsheetCodec.decodeExcel(bytes);
      if (!current()) throw StateError('catalogue_import_context_changed');
      await _batch.run(
        company: company,
        rows: rows,
        isCurrent: current,
        create: (body) => repository.createProduct(company, body),
        image: (id, url, name) => repository.addImage(company, id, {
          'url': url,
          'altText': name,
          'isPrimary': true,
        }),
      );
      if (mounted && current()) {
        widget.onChanged();
        _message(context.strings.catalogImportCompleted(_batch.completed));
      }
    } catch (_) {
      if (mounted) {
        final ar = context.strings.isArabic;
        _notice = !current()
            ? (ar
                  ? 'تغير السياق؛ راجع السجل الأصلي. لم يُعد الإرسال.'
                  : 'Context changed; inspect the original records. No resend.')
            : _batch.reviewRequired
            ? (ar
                  ? 'توقف الاستيراد عند الصف ${_batch.attemptedRow} (${_batch.stage}). اكتمل ${_batch.completed} صفًا فقط، وسُجل إقرار ${_batch.createdIds.length} منتج. لا تعِد الملف كاملًا؛ راجع المنتجات والصور الأصلية أولًا.'
                  : 'Import stopped at row ${_batch.attemptedRow} (${_batch.stage}). Only ${_batch.completed} rows completed; ${_batch.createdIds.length} product acknowledgements retained. Do not resend the whole file; inspect original products and images.')
            : (ar
                  ? 'فشل فحص الملف قبل الإرسال؛ صحح البيانات. لم يبدأ الاستيراد.'
                  : 'File preflight failed before sending; correct the data. Import did not start.');
        _message(_notice!);
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        widget.onBusyChanged?.call(false);
      }
    }
  }

  Future<void> _export() async {
    if (!widget.enabled || _busy) return;
    final company = widget.companyId, repository = widget.repository;
    final pinned = pinMetadataContext(ref, company);
    bool current() =>
        mounted &&
        pinned() &&
        widget.companyId == company &&
        identical(widget.repository, repository);
    if (!current()) return;
    widget.onBusyChanged?.call(true);
    setState(() => _busy = true);
    try {
      final rows = (await repository.products(company))
          .whereType<Map>()
          .map((row) => row.cast<String, dynamic>());
      if (!current()) return;
      final location = await getSaveLocation(
        suggestedName: 'catalog.xlsx',
        acceptedTypeGroups: const [
          XTypeGroup(label: 'Excel', extensions: ['xlsx']),
        ],
      );
      if (location == null || !current()) return;
      final bytes = await CatalogSpreadsheetCodec.encodeExcel(rows);
      if (!current()) return;
      await XFile.fromData(
        Uint8List.fromList(bytes),
        name: 'catalog.xlsx',
        mimeType:
            'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      ).saveTo(location.path);
      if (mounted && current()) {
        _message(context.strings.catalogExportCompleted);
      }
    } catch (_) {
      if (mounted) _message(context.strings.catalogExportError);
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        widget.onBusyChanged?.call(false);
      }
    }
  }

  void _message(String message) =>
      showAutoSnack(context, message);

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_notice != null) Text(_notice!),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Text(context.strings.catalogImportExport),
              OutlinedButton.icon(
                onPressed: !widget.enabled || _busy || _batch.blocked
                    ? null
                    : _import,
                icon: const Icon(Icons.upload_file_outlined),
                label: Text(context.strings.catalogImport),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: !widget.enabled || _busy ? null : _export,
                icon: const Icon(Icons.download_outlined),
                label: Text(context.strings.catalogExport),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
