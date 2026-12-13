part of 'purchase_posting.dart';

/// Append-only repair for legacy supplier FX releases. No liability, quantity,
/// stock, cash or original journal is rewritten. Each source has one new record.
extension SupplierFxReclassification on PurchasePostingEngine {
  static const correctionType = 'supplier_fx_reclassification';

  List<Map<String, dynamic>> _supplierEvents(String company, String invoice) =>
      store
          .list(PurchaseMonetaryPosition.eventType)
          .where(
            (e) => e['company_id'] == company && e['invoice_id'] == invoice,
          )
          .toList()
        ..sort(
          (a, b) => (a['sequence'] as int).compareTo(b['sequence'] as int),
        );

  Map<String, dynamic> _supplierFxHistory(
    Map<String, dynamic> state,
    DateTime at, {
    bool requireCorrected = true,
  }) {
    final company = '${state['company_id']}',
        invoice = '${state['invoice_id']}';
    final events = _supplierEvents(company, invoice);
    final result = SupplierFxHistory.review(events);
    final year = _cashFiscalYear(company, at);
    // Never classify prior-year amounts into a current-year expense silently.
    for (final e in events) {
      if (e['kind'] == 'revaluation' &&
          _cashFiscalYear(company, DateTime.parse('${e['at']}')) != year) {
        throw StateError('supplier_prior_year_unrealized_requires_rollforward');
      }
    }
    final missing = <Map<String, dynamic>>[];
    final expected = <String>{};
    for (final release in (result['legacy_releases'] as List).cast<Map>()) {
      final source = events.singleWhere(
        (e) => e['id'] == release['source_event_id'],
      );
      final key = 'supplier-fx:$company:${source['id']}';
      expected.add(key);
      final old = store.get(correctionType, key);
      if (old == null) {
        missing.add({
          ...Map<String, dynamic>.from(release),
          'source_event_hash': _monetaryHash(source),
        });
        continue;
      }
      final evidence = old['reviewed'];
      if (evidence is! Map ||
          old['id'] != key ||
          old['company_id'] != company ||
          old['invoice_id'] != invoice ||
          old['immutable'] != true ||
          '${old['actor_id'] ?? ''}'.isEmpty ||
          '${old['reason'] ?? ''}'.trim().length < 10 ||
          evidence['source_event_id'] != source['id'] ||
          evidence['source_event_hash'] != _monetaryHash(source) ||
          evidence['released_loss_minor'] != release['released_loss_minor']) {
        throw StateError('supplier_fx_correction_evidence_invalid');
      }
      final when = DateTime.parse('${evidence['at']}').toUtc();
      if (_cashFiscalYear(company, when) != year ||
          when.isBefore(DateTime.parse('${source['at']}')) ||
          when.isAfter(at)) {
        throw StateError('supplier_fx_correction_evidence_invalid');
      }
      final expectedJournal = _supplierCorrectionJournal(state, evidence, key);
      final journal = store.get(StockBook.journalType, key);
      if (journal == null ||
          old['journal_id'] != key ||
          _monetaryHash(journal) != _monetaryHash(expectedJournal) ||
          old['reviewed_hash'] != _monetaryHash(evidence)) {
        throw StateError('supplier_fx_correction_evidence_invalid');
      }
    }
    for (final old in store.list(correctionType)) {
      if (old['company_id'] == company &&
          old['invoice_id'] == invoice &&
          !expected.contains(old['id'])) {
        throw StateError('supplier_fx_orphan_correction_requires_review');
      }
    }
    if (requireCorrected && missing.isNotEmpty) {
      throw StateError('supplier_historical_fx_reclassification_required');
    }
    return {...result, 'missing_corrections': missing};
  }

  Map<String, dynamic> previewSupplierFxCorrection({
    required String company,
    required String invoiceId,
    required DateTime at,
  }) {
    final state = supplierPosition(company, invoiceId), when = at.toUtc();
    if (when.isAfter(DateTime.now().toUtc()) ||
        when.isBefore(DateTime.parse('${state['last_at']}'))) {
      throw StateError('supplier_fx_correction_date_invalid');
    }
    final history = _supplierFxHistory(state, when, requireCorrected: false);
    final missing = (history['missing_corrections'] as List).cast<Map>();
    if (missing.isEmpty) {
      throw StateError('supplier_fx_no_historical_correction');
    }
    final first = missing.first;
    final reviewed = <String, dynamic>{
      'contract': 'supplier_legacy_fx_reclassification_v1',
      'company_id': company,
      'invoice_id': invoiceId,
      'source_event_id': first['source_event_id'],
      'source_event_hash': first['source_event_hash'],
      'released_loss_minor': first['released_loss_minor'],
      'source_position_hash': _monetaryHash(state),
      'history_hash': _monetaryHash(history),
      'at': when.toIso8601String(),
    };
    final key = 'supplier-fx:$company:${first['source_event_id']}';
    final journal = _supplierCorrectionJournal(state, reviewed, key);
    LocalJournalPeriod.assertOpen(store.list, journal);
    return {
      ...reviewed,
      'journal': journal,
      'reviewed_fingerprint': _monetaryHash(reviewed),
    };
  }

  Map<String, dynamic> _supplierCorrectionJournal(
    Map<String, dynamic> state,
    Map evidence,
    String key,
  ) {
    final company = '${state['company_id']}',
        base = '${state['functional_currency']}';
    final amount = evidence['released_loss_minor'];
    if (amount is! int ||
        amount == 0 ||
        amount.abs() > 9007199254740991 ||
        evidence['contract'] != 'supplier_legacy_fx_reclassification_v1' ||
        evidence['company_id'] != company ||
        evidence['invoice_id'] != state['invoice_id']) {
      throw StateError('supplier_fx_correction_evidence_invalid');
    }
    final realized = _dedicatedFx(company, ChartRole.fxRealized, base);
    final unrealized = _dedicatedFx(company, ChartRole.fxUnrealized, base);
    if (realized == unrealized) {
      throw StateError('dedicated_fx_account_required');
    }
    return {
      'id': key,
      'company_id': company,
      'currency': base,
      'memo':
          'إعادة تصنيف مستقلة لفرق ذمة محقق تاريخياً دون إعادة ترحيل السداد',
      'booked_at': evidence['at'],
      'total_debit': amount.abs(),
      'total_credit': amount.abs(),
      'lines': [
        {
          'account': realized,
          'debit': amount > 0 ? amount : 0,
          'credit': amount < 0 ? -amount : 0,
          'memo': 'فرق محقق من السداد المصدر',
        },
        {
          'account': unrealized,
          'debit': amount < 0 ? -amount : 0,
          'credit': amount > 0 ? amount : 0,
          'memo': 'تحرير غير المحقق مرة واحدة',
        },
      ],
      'immutable': true,
      'posting_contract': 'supplier_legacy_fx_reclassification_v1',
      'source_event_id': evidence['source_event_id'],
      'invoice_id': state['invoice_id'],
    };
  }

  Map<String, dynamic> postSupplierFxCorrection({
    required String company,
    required String invoiceId,
    required String actor,
    required String reason,
    required Map<String, dynamic> reviewed,
  }) => store.database.transaction(() {
    if (actor.isEmpty ||
        reason.trim().length < 10 ||
        reason.length > 1000 ||
        reviewed['company_id'] != company ||
        reviewed['invoice_id'] != invoiceId) {
      throw StateError('monetary_identity_or_reason_required');
    }
    final key = 'supplier-fx:$company:${reviewed['source_event_id']}';
    final requestHash = _monetaryHash([actor, reason.trim(), reviewed]);
    final old = store.get(correctionType, key);
    final state = supplierPosition(company, invoiceId);
    if (old != null) {
      if (old['request_hash'] != requestHash) {
        throw StateError('monetary_idempotency_conflict');
      }
      _supplierFxHistory(
        state,
        DateTime.now().toUtc(),
        requireCorrected: false,
      );
      return old;
    }
    final fresh = previewSupplierFxCorrection(
      company: company,
      invoiceId: invoiceId,
      at: DateTime.parse('${reviewed['at']}'),
    );
    if (_monetaryHash(fresh) != _monetaryHash(reviewed)) {
      throw StateError('purchase_reviewed_basis_changed');
    }
    final evidence = Map<String, dynamic>.from(reviewed)
      ..remove('journal')
      ..remove('reviewed_fingerprint');
    final journal = Map<String, dynamic>.from(reviewed['journal'] as Map);
    _write(StockBook.journalType, key, journal);
    final record = {
      'id': key,
      'company_id': company,
      'invoice_id': invoiceId,
      'journal_id': key,
      'actor_id': actor,
      'reason': reason.trim(),
      'reviewed': evidence,
      'reviewed_hash': _monetaryHash(evidence),
      'request_hash': requestHash,
      'immutable': true,
    };
    _write(correctionType, key, record);
    _write('audit_event', key, {
      'company_id': company,
      'actor_id': actor,
      'action': 'supplier_legacy_fx_reclassified',
      'invoice_id': invoiceId,
      'source_event_id': reviewed['source_event_id'],
      'journal_id': key,
      'at': reviewed['at'],
      'reason': reason.trim(),
    });
    if (_monetaryHash(supplierPosition(company, invoiceId)) !=
        _monetaryHash(state)) {
      throw StateError('supplier_fx_correction_changed_liability');
    }
    _supplierFxHistory(state, DateTime.now().toUtc(), requireCorrected: false);
    return record;
  });
}
