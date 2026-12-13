import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';

import 'document_output.dart';

/// Independently testable real footer UI. The platform adapter is injected;
/// no PDF rasterizer, API or business database is involved in action dispatch.
class DocumentActionsPanel extends StatefulWidget {
  const DocumentActionsPanel({
    super.key,
    required this.bytes,
    required this.fileName,
    required this.isCurrent,
    required this.output,
    this.canSave = true,
    this.canShare = true,
    this.canPrint = true,
    this.canRaster = true,
    this.pageFormat = PdfPageFormat.a5,
    this.layoutBuilder,
  });
  final Uint8List bytes;
  final String fileName;
  final bool Function() isCurrent;
  final DocumentOutputPort output;
  final bool canSave, canShare, canPrint, canRaster;
  final PdfPageFormat pageFormat;
  final Widget Function(BuildContext, Widget top, Widget bottom)? layoutBuilder;
  @override
  State<DocumentActionsPanel> createState() => _DocumentActionsPanelState();
}

class _DocumentActionsPanelState extends State<DocumentActionsPanel> {
  late final Uint8List _bytes;
  @override
  void initState() {
    super.initState();
    // Capture eagerly before any caller can change the source buffer.
    _bytes = Uint8List.fromList(widget.bytes);
  }

  bool _busy = false;
  String? _notice;
  bool get _ar => Localizations.localeOf(context).languageCode == 'ar';
  void _requireCurrent() {
    if (!mounted || !widget.isCurrent()) {
      throw StateError('document_context_changed');
    }
  }

  Future<void> _run(String kind, BuildContext anchor) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      _requireCurrent();
      final box = anchor.findRenderObject() as RenderBox?;
      final origin = box == null
          ? null
          : box.localToGlobal(Offset.zero) & box.size;
      final result = switch (kind) {
        'save' =>
          widget.canSave
              ? await widget.output.save(
                  _bytes,
                  widget.fileName,
                  _requireCurrent,
                )
              : await widget.output.sharePdf(
                  _bytes,
                  widget.fileName,
                  origin,
                  _requireCurrent,
                ),
        'share' => await widget.output.sharePdf(
          _bytes,
          widget.fileName,
          origin,
          _requireCurrent,
        ),
        'print' => await widget.output.printPdf(
          _bytes,
          widget.fileName,
          _requireCurrent,
          pageFormat: widget.pageFormat,
        ),
        'images' => await widget.output.saveImages(
          _bytes,
          widget.fileName,
          origin,
          _requireCurrent,
        ),
        _ => throw StateError('unknown_document_action'),
      };
      _requireCurrent();
      setState(
        () => _notice = switch (result) {
          DocumentOutputResult.completed =>
            _ar ? 'اكتملت العملية.' : 'Operation completed.',
          DocumentOutputResult.cancelled =>
            _ar ? 'أُلغيت العملية دون إعلان نجاح.' : 'Operation cancelled.',
          DocumentOutputResult.unconfirmed =>
            _ar
                ? 'تم تسليم الطلب للنظام؛ لم يتأكد الحفظ أو المشاركة.'
                : 'Handed to the system; saving or sharing was not confirmed.',
        },
      );
    } catch (_) {
      if (mounted) {
        setState(
          () => _notice = _ar
              ? 'تعذرت العملية أو تغيرت الصلاحيات. للملفات الكبيرة استخدم PDF الكامل.'
              : 'Operation unavailable or access changed. For large documents use the complete PDF.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final top = Container(
      key: const ValueKey('document-top-actions'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border(
          bottom: BorderSide(color: Theme.of(context).dividerColor),
        ),
      ),
      child: Row(
        // Physical positions are intentional in both Arabic and English.
        textDirection: TextDirection.ltr,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          if (widget.canPrint)
            Builder(
              builder: (anchor) => IconButton(
                key: const ValueKey('document-print'),
                tooltip: _ar ? 'طباعة' : 'Print',
                onPressed: _busy ? null : () => _run('print', anchor),
                icon: const Icon(Icons.print_outlined, size: 21),
              ),
            )
          else
            const SizedBox(width: 48),
          if (widget.canSave || widget.canShare)
            Builder(
              builder: (anchor) => TextButton.icon(
                key: const ValueKey('document-save'),
                onPressed: _busy ? null : () => _run('save', anchor),
                icon: const Icon(Icons.picture_as_pdf_outlined, size: 19),
                label: Text(_ar ? 'تصدير PDF' : 'Export PDF'),
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    final bottom = SafeArea(
      top: false,
      child: Container(
        key: const ValueKey('document-bottom-actions'),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          border: Border(
            top: BorderSide(color: Theme.of(context).dividerColor),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_busy) const LinearProgressIndicator(),
            if (_notice != null)
              Semantics(
                liveRegion: true,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(_notice!),
                ),
              ),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 16,
              runSpacing: 8,
              children: [
                if (widget.canRaster && (widget.canSave || widget.canShare))
                  _button('images', Icons.image_outlined, _ar ? 'حفظ' : 'Save'),
                if (widget.canShare)
                  _button(
                    'share',
                    Icons.share_outlined,
                    _ar ? 'مشاركة' : 'Share',
                  ),
              ],
            ),
          ],
        ),
      ),
    );
    return PopScope(
      canPop: !_busy,
      child:
          widget.layoutBuilder?.call(context, top, bottom) ??
          Column(mainAxisSize: MainAxisSize.min, children: [top, bottom]),
    );
  }

  Widget _button(String kind, IconData icon, String label) => Builder(
    builder: (anchor) => OutlinedButton.icon(
      key: ValueKey('document-$kind'),
      onPressed: _busy ? null : () => _run(kind, anchor),
      icon: Icon(icon, size: 20),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(112, 46),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      ),
    ),
  );
}
