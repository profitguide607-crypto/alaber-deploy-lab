import '../../core/database/local_entity_store.dart';
import '../../core/database/local_database.dart';
import '../catalog/engine/catalog_stock.dart';

/// One receipt register and one sequence per company/year. Registration reuses
/// an already posted journal; it never creates a second cash entry.
class ReceiptRegister {
  ReceiptRegister(this.store);
  final LocalEntityStore store;
  static const type = 'receipt_voucher';

  Map<String, dynamic> record({
    required String company,
    required String operationId,
    required String journalId,
    required String source,
    required Map<String, dynamic> data,
    required DateTime at,
  }) {
    if (!{'administrative', 'invoice'}.contains(source)) {
      throw StateError('receipt_source_invalid');
    }
    final id = '$company:$operationId';
    final existing = store.get(type, id);
    if (existing != null) {
      if (existing['journal_id'] != journalId ||
          existing['source'] != source ||
          existing['amount_minor'] != data['amount_minor']) {
        throw StateError('idempotency_conflict');
      }
      return existing;
    }
    final journal = store.get(StockBook.journalType, journalId);
    if (journal == null ||
        journal['company_id'] != company ||
        journal['currency'] != data['currency'] ||
        journal['total_debit'] != data['amount_minor'] ||
        journal['total_credit'] != data['amount_minor']) {
      throw StateError('receipt_journal_mismatch');
    }
    return store.database.transaction(() {
      final sequenceId = '$company:${at.toUtc().year}';
      // Scan existing sequence suffixes once on upgrade; legacy RV-operation
      // identifiers are preserved and never renumbered.
      var last =
          (store.get('receipt_sequence', sequenceId)?['value'] as num?)
              ?.toInt() ??
          0;
      for (final r in store.list(type)) {
        if (r['company_id'] != company) continue;
        final text = '${r['voucher_number']}';
        // الترقيم الجديد أرقام فقط؛ القديم RV-* يُقرأ لتكمل التسلسل فوق
        // أعلى رقم قديم دون إعادة ترقيم البيانات المحفوظة.
        final match =
            RegExp(r'^(\d+)$').firstMatch(text) ??
            RegExp('^RV-${at.toUtc().year}-(\\d+)\$').firstMatch(text);
        if (match != null) {
          final n = int.parse(match.group(1)!);
          if (n > last) last = n;
        }
      }
      final next = last + 1;
      final row = <String, dynamic>{
        ...data,
        'id': operationId,
        'company_id': company,
        '_company': company,
        'source': source,
        'journal_id': journalId,
        'voucher_number': '$next',
        'at': at.toUtc().toIso8601String(),
        'created_at':
            data['created_at'] ?? DateTime.now().toUtc().toIso8601String(),
      };
      store.put(
        type: 'receipt_sequence',
        id: sequenceId,
        payload: {'company_id': company, 'value': next},
      );
      store.put(type: type, id: id, payload: row);
      return row;
    });
  }
}
