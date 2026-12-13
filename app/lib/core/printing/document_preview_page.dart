import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

import 'document_actions_panel.dart';
import 'document_output_port.dart';

/// One guarded controller places export/print above, image-save/share below.
class DocumentPreviewPage extends StatefulWidget {
  const DocumentPreviewPage({
    super.key,
    required this.bytes,
    required this.title,
    required this.fileName,
    required this.isCurrent,
    this.output = const PlatformDocumentOutput(),
    this.canSave = true,
    this.canShare = true,
    this.canPrint = true,
    this.canRaster = true,
    this.pageFormat = PdfPageFormat.a5,
  });
  final Uint8List bytes;
  final String title, fileName;
  final bool Function() isCurrent;
  final DocumentOutputPort output;
  final bool canSave, canShare, canPrint, canRaster;
  final PdfPageFormat pageFormat;
  @override
  State<DocumentPreviewPage> createState() => _DocumentPreviewPageState();
}

class _DocumentPreviewPageState extends State<DocumentPreviewPage> {
  late final Uint8List _bytes;
  @override
  void initState() {
    super.initState();
    // Capture eagerly before any caller can change the source buffer.
    _bytes = Uint8List.fromList(widget.bytes);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: DocumentActionsPanel(
      bytes: _bytes,
      fileName: widget.fileName,
      isCurrent: widget.isCurrent,
      output: widget.output,
      canSave: widget.canSave,
      canShare: widget.canShare,
      canPrint: widget.canPrint,
      canRaster: widget.canRaster,
      pageFormat: widget.pageFormat,
      layoutBuilder: (context, top, bottom) => Column(
        children: [
          top,
          Expanded(
            child: PdfPreview(
              build: (_) async {
                if (!mounted || !widget.isCurrent()) {
                  throw StateError('document_access_changed');
                }
                return _bytes;
              },
              initialPageFormat: widget.pageFormat,
              pageFormats: {'Document': widget.pageFormat},
              useActions: false,
              allowPrinting: false,
              allowSharing: false,
              canChangePageFormat: false,
              canChangeOrientation: false,
              canDebug: false,
              dynamicLayout: false,
              pdfFileName: widget.fileName,
              scrollViewDecoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerLow,
              ),
              previewPageMargin: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 14,
              ),
              pdfPreviewPageDecoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x14000000),
                    blurRadius: 12,
                    offset: Offset(0, 3),
                  ),
                ],
              ),
              maxPageWidth: widget.pageFormat.width * 1.35,
              onError: (_, _) => const Center(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                    'المعاينة غير متاحة على هذا الجهاز؛ يمكنك حفظ ملف PDF الكامل.',
                  ),
                ),
              ),
            ),
          ),
          bottom,
        ],
      ),
    ),
  );
}
