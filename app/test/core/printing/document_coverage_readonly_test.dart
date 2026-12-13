import 'dart:io';

import 'package:app/core/printing/document_snapshot.dart';
import 'package:app/features/company/category_tree_policy.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';

/// Format/source contracts only. No database, business posting, API or seed data.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  DocumentSnapshot blank({
    bool report = false,
    List<(String, String)> fields = const [],
  }) => DocumentSnapshot(
    title: 'معاينة تنسيق فارغة',
    companyName: 'معاينة فقط',
    identity: '—',
    notice: 'معاينة تنسيق فقط؛ ليست معاملة أو إثبات دفع.',
    report: report,
    fields: fields,
  );
  test(
    'existing design adapter uses compact customer paper and A4 report paper',
    () {
      expect(blank().pageFormat, PdfPageFormat.a5);
      expect(blank(report: true).pageFormat, PdfPageFormat.a4);
    },
  );
  test('snapshot freezes caller lists before an asynchronous PDF render', () {
    final fields = [('حقل', '—')];
    final doc = blank(fields: fields);
    fields[0] = ('تغير خارجي', '—');
    expect(doc.fields.single.$1, 'حقل');
    expect(() => doc.fields.clear(), throwsUnsupportedError);
  });
  test(
    'blank adapter produces embedded-font A5 and A4 PDF without records',
    () async {
      for (final report in [false, true]) {
        final bytes = await blank(
          report: report,
          fields: [('رقم المستند', '—')],
        ).toPdf();
        expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
        expect(String.fromCharCodes(bytes), contains('/FontFile2'));
        const dir = String.fromEnvironment('R21_COVERAGE_PROOF_DIR');
        if (dir.isNotEmpty) {
          Directory(dir).createSync(recursive: true);
          File('$dir/${report ? 'a4-report-adapter' : 'a5-record-adapter'}.pdf')
              .writeAsBytesSync(bytes);
        }
      }
    },
  );
  test('overlong snapshot input is rejected rather than truncated or partially printed', () async {
    await expectLater(
      blank(fields: [('حقل', 'x' * 20001)]).toPdf(),
      throwsStateError,
    );
  });
  test(
    'category failure mapping is actionable without leaking error strings',
    () {
      expect(
        CategoryTreePolicy.saveFailure(StateError('category_parent_cycle')),
        contains('فروعه'),
      );
      expect(
        CategoryTreePolicy.saveFailure(StateError('category_access_denied')),
        contains('صلاحية'),
      );
      expect(
        CategoryTreePolicy.saveFailure(StateError('private/secret/stack')),
        isNot(contains('secret')),
      );
    },
  );
  test(
    'local document projection contains no posting, mutation or queue calls',
    () {
      final source = File('lib/core/printing/record_print_projection.dart')
          .readAsStringSync();
      for (final marker in [
        'store.put(',
        '.postInvoice(',
        '.postReturn(',
        '.putAndQueue(',
        '.post(entry',
      ]) {
        expect(source, isNot(contains(marker)));
      }
      expect(source, contains("journal['currency'] != currency"));
      expect(
        source,
        contains("journal['total_credit'] != row['amount_minor']"),
      );
      expect(source, contains('print_record_scope_invalid'));
    },
  );
  test(
    'remaining real document screens all use the shared preview boundary',
    () {
      for (final path in [
        'purchasing/purchase_invoice_detail_screen.dart',
        'accounting/receipt_voucher_screen.dart',
        'orders/customer_statement_screen.dart',
        'purchasing/purchasing_screen.dart',
        'notifications/notifications_screen.dart',
        'accounting/journal_entries_screen.dart',
        'catalog/inventory_history_panels.dart',
      ]) {
        expect(
          File('lib/features/$path').readAsStringSync(),
          contains('SnapshotDocumentAction('),
          reason: path,
        );
      }
      final action = File('lib/core/printing/snapshot_document_action.dart')
          .readAsStringSync();
      expect(action, contains('pinDocumentRead'));
      expect(action, contains('showGuardedDocumentPreview'));
    },
  );
  test('supplier statement rejects stale company actor supplier and generation results', () {
    final source = File('lib/features/purchasing/purchasing_statement.dart')
        .readAsStringSync();
    for (final marker in [
      'generation == _statementGeneration',
      'selectedCompanyProvider',
      '_supplierId == supplierId',
      'identical(actor',
      'current()',
    ]) {
      expect(source, contains(marker));
    }
  });
}
