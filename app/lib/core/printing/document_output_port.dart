import 'package:archive/archive.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart' as share;

import 'document_output.dart';
export 'document_output.dart';

class PlatformDocumentOutput implements DocumentOutputPort {
  const PlatformDocumentOutput();

  Future<DocumentOutputResult> saveFile(
    Uint8List bytes,
    String name,
    String mime,
    String extension,
    void Function() requireCurrent, {
    Rect? origin,
  }) => _save(bytes, name, mime, extension, requireCurrent, origin: origin);

  Future<DocumentOutputResult> _save(
    Uint8List bytes,
    String name,
    String mime,
    String extension,
    void Function() requireCurrent, {
    Rect? origin,
  }) async {
    requireCurrent();
    final mobile =
        !kIsWeb &&
        {
          TargetPlatform.android,
          TargetPlatform.iOS,
        }.contains(defaultTargetPlatform);
    if (mobile) {
      final result = await share.SharePlus.instance.share(
        share.ShareParams(
          files: [share.XFile.fromData(bytes, name: name, mimeType: mime)],
          fileNameOverrides: [name],
          downloadFallbackEnabled: false,
          sharePositionOrigin: origin,
        ),
      );
      return result.status == share.ShareResultStatus.dismissed
          ? DocumentOutputResult.cancelled
          : DocumentOutputResult.unconfirmed;
    }
    if (!DocumentOutputSupport.canSave(
      web: kIsWeb,
      platform: defaultTargetPlatform,
    )) {
      throw UnsupportedError('document_save_not_supported');
    }
    final location = await getSaveLocation(
      suggestedName: name,
      acceptedTypeGroups: [
        XTypeGroup(label: extension.toUpperCase(), extensions: [extension]),
      ],
    );
    requireCurrent();
    if (location == null) return DocumentOutputResult.cancelled;
    await XFile.fromData(
      bytes,
      name: name,
      mimeType: mime,
    ).saveTo(location.path);
    return kIsWeb
        ? DocumentOutputResult.unconfirmed
        : DocumentOutputResult.completed;
  }

  @override
  Future<DocumentOutputResult> save(
    Uint8List bytes,
    String name,
    void Function() requireCurrent,
  ) => _save(bytes, name, 'application/pdf', 'pdf', requireCurrent);

  @override
  Future<DocumentOutputResult> sharePdf(
    Uint8List bytes,
    String name,
    Rect? origin,
    void Function() requireCurrent,
  ) async {
    requireCurrent();
    if (!DocumentOutputSupport.canShare(
      web: kIsWeb,
      platform: defaultTargetPlatform,
    )) {
      throw UnsupportedError('document_file_share_not_supported');
    }
    final result = await share.SharePlus.instance.share(
      share.ShareParams(
        files: [
          share.XFile.fromData(bytes, name: name, mimeType: 'application/pdf'),
        ],
        fileNameOverrides: [name],
        sharePositionOrigin: origin,
      ),
    );
    return switch (result.status) {
      share.ShareResultStatus.success => DocumentOutputResult.completed,
      share.ShareResultStatus.dismissed => DocumentOutputResult.cancelled,
      _ => DocumentOutputResult.unconfirmed,
    };
  }

  @override
  Future<DocumentOutputResult> printPdf(
    Uint8List bytes,
    String name,
    void Function() requireCurrent, {
    PdfPageFormat pageFormat = PdfPageFormat.a5,
  }) async {
    requireCurrent();
    final completed = await Printing.layoutPdf(
      name: name,
      format: pageFormat,
      dynamicLayout: false,
      // Always open the system picker; never pin or silently select a printer.
      usePrinterSettings: true,
      forceCustomPrintPaper: false,
      onLayout: (_) async {
        requireCurrent();
        return bytes;
      },
    );
    return completed
        ? DocumentOutputResult.completed
        : DocumentOutputResult.cancelled;
  }

  @override
  Future<DocumentOutputResult> saveImages(
    Uint8List bytes,
    String name,
    Rect? origin,
    void Function() requireCurrent,
  ) async {
    final archive = Archive();
    var total = 0, pages = 0;
    Uint8List? first;
    requireCurrent();
    await for (final image in Printing.raster(bytes, dpi: 300)) {
      requireCurrent();
      final png = await image.toPng();
      requireCurrent();
      total += png.length;
      pages++;
      if (pages > 100 || total > 64 * 1024 * 1024) {
        throw StateError('document_images_use_complete_pdf');
      }
      first ??= png;
      archive.add(
        ArchiveFile(
          'page-${pages.toString().padLeft(3, '0')}.png',
          png.length,
          png,
        ),
      );
    }
    requireCurrent();
    if (pages == 0) throw StateError('document_has_no_pages');
    final base = name.replaceFirst(RegExp(r'\.pdf$', caseSensitive: false), '');
    if (pages == 1) {
      return _save(
        first!,
        '$base.png',
        'image/png',
        'png',
        requireCurrent,
        origin: origin,
      );
    }
    // Multi-page documents keep their original single-file PDF format;
    // archive compression stays an optional user choice, never forced.
    return _save(
      bytes,
      '$base.pdf',
      'application/pdf',
      'pdf',
      requireCurrent,
      origin: origin,
    );
  }
}
