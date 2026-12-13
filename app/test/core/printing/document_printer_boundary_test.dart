import 'dart:io';

import 'package:app/core/printing/document_output_port.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:printing/src/interface.dart';

/// Platform boundary test only: not a device print or a business transaction.
class _Picker extends PrintingPlatform {
  Printer? printer;
  bool? printerSettings, customPaper;
  LayoutCallback? callback;
  bool accepted = false;
  int calls = 0;
  @override
  Future<bool> layoutPdf(
    Printer? printer,
    LayoutCallback onLayout,
    String name,
    PdfPageFormat format,
    bool dynamicLayout,
    bool usePrinterSettings,
    OutputType outputType,
    bool forceCustomPrintPaper,
    bool windowsModernDialog,
  ) async {
    this.printer = printer;
    printerSettings = usePrinterSettings;
    customPaper = forceCustomPrintPaper;
    callback = onLayout;
    calls++;
    return accepted;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final previous = PrintingPlatform.instance;
  late _Picker picker;
  setUp(() => PrintingPlatform.instance = picker = _Picker());
  tearDown(() => PrintingPlatform.instance = previous);

  test(
    'print dispatch opens system selection without pinning a printer or paper',
    () async {
      final result = await const PlatformDocumentOutput().printPdf(
        Uint8List.fromList('%PDF-boundary-only'.codeUnits),
        'blank.pdf',
        () {},
      );
      expect(picker.calls, 1);
      expect(picker.printer, isNull);
      expect(picker.printerSettings, true);
      expect(picker.customPaper, false);
      expect(result, DocumentOutputResult.cancelled);
    },
  );
  test(
    'printer paper choice never changes the frozen document bytes',
    () async {
      picker.accepted = true;
      var current = true;
      final bytes = Uint8List.fromList('%PDF-frozen-only'.codeUnits);
      final result = await const PlatformDocumentOutput().printPdf(
        bytes,
        'blank.pdf',
        () {
          if (!current) throw StateError('context_changed');
        },
        pageFormat: PdfPageFormat.a4,
      );
      expect(result, DocumentOutputResult.completed);
      expect(await picker.callback!(PdfPageFormat.a5), bytes);
      current = false;
      await expectLater(picker.callback!(PdfPageFormat.a4), throwsStateError);
    },
  );
  test(
    'purchase print adapter is read-only and scoped, with no offline fake PDF',
    () {
      final source = File('lib/features/purchasing/purchasing_repository.dart')
          .readAsStringSync();
      final method = source.substring(
        source.indexOf('Future<Uint8List> invoicePdf('),
        source.indexOf('Future<Map<String, dynamic>> detail('),
      );
      for (final marker in [
        'runRepositoryWork',
        'selectedCompanyProvider',
        'networkSettingsProvider',
      ]) {
        expect(method, contains(marker));
      }
      expect(
        method,
        contains('LocalPurchasingProjection(local.store, c).isLocal'),
      );
      expect(method, contains('ResponseType.bytes'));
      for (final forbidden in [
        'store.put(',
        '.pending(',
        '.post<',
        'catch (',
      ]) {
        expect(method, isNot(contains(forbidden)));
      }
    },
  );
  test('purchase detail reuses the existing preview only for server-backed documents', () {
    final source = File(
      'lib/features/purchasing/purchase_invoice_detail_screen.dart',
    ).readAsStringSync();
    expect(source, contains('InvoiceDownloadActions('));
    expect(source, contains('isPurchase: true'));
    expect(source, contains("row['local_invoice'] != true"));
    expect(source, contains("row['local_pending'] != true"));
    final actions = File('lib/features/orders/invoice_download_actions.dart')
        .readAsStringSync();
    expect(actions, contains('purchase == widget.isPurchase'));
    expect(actions, contains('showGuardedDocumentPreview'));
  });
}
