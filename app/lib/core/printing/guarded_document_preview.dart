import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';
import 'package:pdf/pdf.dart';

import '../database/local_database.dart';
import '../routing/app_preferences.dart';
import '../session/session_providers.dart';
import 'document_preview_page.dart';
import 'document_output.dart';

/// Freeze who, which company, workspace and maintenance generation authorized
/// the read. Preview actions never silently fetch a newer/different document.
bool Function() pinDocumentRead(
  WidgetRef ref,
  bool Function() mounted, {
  String? expectedCompany,
}) {
  final actor = ref.read(sessionProvider).asData?.value;
  final db = ref.read(localDatabaseProvider).asData?.value;
  final company = ref.read(selectedCompanyProvider);
  final network = ref.read(networkSettingsProvider);
  final fence = db?.networkFenceToken;
  return () =>
      mounted() &&
      actor != null &&
      db != null &&
      actor.isActive &&
      !actor.mustChangePassword &&
      !actor.isGuest &&
      !db.isClosed &&
      !db.isMaintenanceActive &&
      identical(fence, db.networkFenceToken) &&
      identical(actor, ref.read(sessionProvider).asData?.value) &&
      identical(db, ref.read(localDatabaseProvider).asData?.value) &&
      identical(network, ref.read(networkSettingsProvider)) &&
      company == ref.read(selectedCompanyProvider) &&
      (expectedCompany == null || expectedCompany == company);
}

Future<void> showGuardedDocumentPreview(
  BuildContext context, {
  required Uint8List bytes,
  required String title,
  required String fileName,
  required bool Function() isCurrent,
  PdfPageFormat pageFormat = PdfPageFormat.a5,
}) async {
  if (!context.mounted || !isCurrent()) {
    throw StateError('document_access_changed');
  }
  if (bytes.length < 5 || String.fromCharCodes(bytes.take(5)) != '%PDF-') {
    throw const FormatException('document_pdf_required');
  }
  final frozen = Uint8List.fromList(bytes);
  var capabilities = PrintingInfo.unavailable;
  try {
    capabilities = await Printing.info();
  } catch (_) {
    // Save/share remain available; unsupported print/raster controls are hidden.
  }
  if (!context.mounted || !isCurrent()) return;
  final safeName = fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '-');
  await Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => Consumer(
        builder: (context, ref, _) {
          ref.watch(sessionProvider);
          ref.watch(localDatabaseProvider);
          ref.watch(selectedCompanyProvider);
          ref.watch(networkSettingsProvider);
          if (!isCurrent()) {
            return Scaffold(
              appBar: AppBar(),
              body: const Center(
                child: Text(
                  'تغيرت الجلسة أو الصلاحيات؛ أُغلقت معاينة المستند.',
                ),
              ),
            );
          }
          return DocumentPreviewPage(
            bytes: frozen,
            title: title,
            fileName: safeName,
            isCurrent: isCurrent,
            pageFormat: pageFormat,
            canSave: DocumentOutputSupport.canSave(
              web: kIsWeb,
              platform: defaultTargetPlatform,
            ),
            canShare: DocumentOutputSupport.canShare(
              web: kIsWeb,
              platform: defaultTargetPlatform,
            ),
            canPrint: capabilities.canPrint,
            canRaster:
                capabilities.canRaster &&
                (DocumentOutputSupport.canSave(
                      web: kIsWeb,
                      platform: defaultTargetPlatform,
                    ) ||
                    DocumentOutputSupport.canShare(
                      web: kIsWeb,
                      platform: defaultTargetPlatform,
                    )),
          );
        },
      ),
    ),
  );
}
