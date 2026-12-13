import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';
import 'package:pdf/pdf.dart';

/// Explicit plugin support, not just 'not mobile'. Linux cannot share files;
/// Fuchsia has no registered save/share adapter. Web uses download fallback.
abstract final class DocumentOutputSupport {
  static bool canSave({required bool web, required TargetPlatform platform}) =>
      web ||
      {
        TargetPlatform.linux,
        TargetPlatform.macOS,
        TargetPlatform.windows,
      }.contains(platform);

  static bool canShare({required bool web, required TargetPlatform platform}) =>
      !web &&
      {
        TargetPlatform.android,
        TargetPlatform.iOS,
        TargetPlatform.macOS,
        TargetPlatform.windows,
      }.contains(platform);
}

enum DocumentOutputResult { completed, cancelled, unconfirmed }

/// OS output boundary. Implementations never fetch or change a business record.
abstract class DocumentOutputPort {
  Future<DocumentOutputResult> save(
    Uint8List bytes,
    String name,
    void Function() requireCurrent,
  );
  Future<DocumentOutputResult> sharePdf(
    Uint8List bytes,
    String name,
    Rect? origin,
    void Function() requireCurrent,
  );
  Future<DocumentOutputResult> printPdf(
    Uint8List bytes,
    String name,
    void Function() requireCurrent, {
    PdfPageFormat pageFormat = PdfPageFormat.a5,
  });
  Future<DocumentOutputResult> saveImages(
    Uint8List bytes,
    String name,
    Rect? origin,
    void Function() requireCurrent,
  );
}
