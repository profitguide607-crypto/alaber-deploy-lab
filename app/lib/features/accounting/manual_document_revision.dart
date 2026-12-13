import 'local_journal.dart';
import 'payment_voucher.dart';
import 'receipt_voucher.dart';
import 'manual_sales_posting.dart';
import '../catalog/engine/catalog_stock.dart';
import 'default_chart_of_accounts.dart';
import 'local_sales_accounting.dart';
import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';

/// R161: تعديل المستندات اليدوية المرحّلة — وحدة آمنة متكاملة داخل معاملة
/// واحدة (SAVEPOINT): قيد إلغاء حقيقي معكوس الأطراف للمستند السابق، ثم
/// إعادة ترحيل النسخة المصحّحة تحت معرّف عملية جديد (القيد المرحّل غير
/// قابل للكتابة: immutable_journal_requires_reversal)، ثم سجل تدقيق بالقيم
/// قبل وبعد واسم المنفّذ ووقته. فشل أي خطوة يرجع المعاملة كاملة فلا يبقى
/// المستند ملغى الترحيل ولا تتكرر القيود. التعديل لصلاحية «المدير الإداري
/// المخوّل» فقط: مالك مساحة العمل أو صلاحية companies:manage.
class ManualDocumentRevisionService {
  ManualDocumentRevisionService(this.store);
  final LocalEntityStore store;

  /// بوابة الصلاحية: مالك مساحة العمل أو صلاحية إدارة الشركات على الشركة.
  bool canEdit({
    required bool isWorkspaceOwner,
    required bool hasCompaniesManage,
  }) =>
      isWorkspaceOwner || hasCompaniesManage;

  void _assertEditor({
    required bool isWorkspaceOwner,
    required bool hasCompaniesManage,
  }) {
    if (!canEdit(
      isWorkspaceOwner: isWorkspaceOwner,
      hasCompaniesManage: hasCompaniesManage,
    )) {
      throw StateError('document_edit_permission_denied');
    }
  }

  /// قيد إلغاء حقيقي: عكس أطراف القيد الأصلي بأ amounts الواقعية —
  /// يعيد الأرصدة إلى ما قبل المستند، ويبقى القيد الأصلي سليمًا (قراءة فقط).
  String _reverse(String company, String entryId) {
    final journal = store.get('catalog_journal_entry', entryId);
    if (journal == null ||
        '${journal['company_id'] ?? journal['_company']}' != company) {
      throw StateError('revision_journal_not_found');
    }
    final lines = <JournalLine>[];
    for (final line in (journal['lines'] as List? ?? []).whereType<Map>()) {
      final debit = (line['debit'] as num?)?.toInt() ?? 0;
      final credit = (line['credit'] as num?)?.toInt() ?? 0;
      if (debit == 0 && credit == 0) continue;
      lines.add(
        debit > 0
            ? JournalLine(
                account: '${line['account']}',
                credit: debit,
                memo: 'عكس ${journal['id']}',
              )
            : JournalLine(
                account: '${line['account']}',
                debit: credit,
                memo: 'عكس ${journal['id']}',
              ),
      );
    }
    if (lines.isEmpty) throw StateError('revision_journal_empty');
    final reversalId = 'rev:$entryId';
    if (store.get('catalog_journal_entry', reversalId) != null) {
      throw StateError('document_already_revised');
    }
    LocalSalesAccounting(store).post(
      JournalEntry(
        id: reversalId,
        companyId: company,
        currency: '${journal['currency']}',
        memo: 'إلغاء ترحيل $entryId قبل التعديل',
        bookedAt: DateTime.now().toUtc(),
        lines: lines,
      ),
    );
    return reversalId;
  }

  String _journalId({
    required String kind,
    required String company,
    required String operationId,
  }) {
    switch (kind) {
      case 'payment_voucher':
        return 'pv:$company:$operationId';
      case 'receipt_voucher':
        return 'voucher:$company:$operationId';
      case 'manual_sales_posting':
        return 'msale:$company:$operationId';
      case 'manual_journal':
        return operationId; // معرّف القيد اليدوي الكامل (mj:company:op)
      default:
        throw StateError('revision_kind_unknown');
    }
  }

  /// نوع السجل المخزّن حسب نوع المستند.
  String _registerType(String kind) =>
      kind == 'manual_journal' ? 'catalog_journal_entry' : kind;

  /// معرّف السجل الدقيق في المخزن حسب نوع المستند.
  String _docRef({
    required String kind,
    required String company,
    required String operationId,
  }) =>
      kind == 'manual_journal' ? operationId : '$company:$operationId';

  /// R163: حجب تعديل فاتورة مبيعات لها حركات مخزنية لاحقة على أصنافها —
  /// (مردود مسجَّل على الفاتورة، أو حركة مخزون بتاريخ أحدث من الفاتورة).
  /// سبب الحجب: تعديل الفاتورة يجعل المطابقة المحاسبية والمخزنية غير
  /// صحيحة؛ يُرفع الحجب فقط بعد معالجة تعارض حركة الصنف بطريقة سليمة.
  bool hasLaterStockMoves(
    String company,
    String invoiceId,
    Map<String, dynamic> invoice,
  ) {
    for (final r in store.list(SalesPostingEngine.returnType)) {
      if ((r['company_id'] ?? r['_company']) != company) continue;
      if ('${r['invoice_id'] ?? ''}' != invoiceId) continue;
      if (r['deleted'] == 1) continue;
      return true;
    }
    final bookedAt = DateTime.tryParse('${invoice['booked_at'] ?? ''}');
    if (bookedAt == null) return false;
    for (final m in store.list(StockBook.type)) {
      if ((m['company_id'] ?? m['_company']) != company) continue;
      if ('${m['id'] ?? ''}'.startsWith('msale:$company:$invoiceId:')) {
        continue; // حركات الفاتورة نفسها ليست «لاحقة»
      }
      final at = DateTime.tryParse('${m['at'] ?? ''}');
      if (at != null && at.isAfter(bookedAt)) return true;
    }
    return false;
  }

  /// إعادة الترحيل بمعرّف عملية جديد (لان القيد المرحّل غير قابل للكتابة).
  Map<String, dynamic> _repost({
    required String kind,
    required String company,
    required String newOperationId,
    required String actor,
    required Map<String, dynamic> original,
    required Map<String, dynamic> edited,
    required DateTime at,
  }) {
    switch (kind) {
      case 'payment_voucher':
        return {
          ...PaymentVoucherService(store).postLines(
            company: company,
            operationId: newOperationId,
            currency: '${edited['currency'] ?? original['currency']}',
            at: at,
            actor: actor,
            sourceRole:
                '${edited['source_role'] ?? original['source_role'] ?? ChartRole.cashDrawer}',
            payeeName: '${edited['payee_name'] ?? original['payee_name'] ?? ''}',
            reference: '${edited['reference'] ?? original['reference'] ?? ''}',
            lines: [
              for (final line
                  in (edited['lines'] as List? ?? []).whereType<Map>())
                (
                  '${line['side'] ?? 'debit'}',
                  '${line['account']}',
                  (line['amount_minor'] as num).toInt(),
                ),
            ],
          ),
          'supersedes': original['id'],
        };
      case 'receipt_voucher':
        return {
          ...ReceiptVoucherService(store).postLines(
            company: company,
            operationId: newOperationId,
            currency: '${edited['currency'] ?? original['currency']}',
            at: at,
            actor: actor,
            destinationRole:
                '${edited['destination_role'] ?? original['destination_role'] ?? ChartRole.cashDrawer}',
            payerName: '${edited['payer_name'] ?? original['payer_name'] ?? ''}',
            reference: '${edited['reference'] ?? original['reference'] ?? ''}',
            customerId: '${original['customer_id'] ?? ''}'.isEmpty
                ? null
                : '${original['customer_id']}',
            // الوجهة النقدية مدينة تلقائياً بالفرق (فلسفة postLines) —
            // نمرر أطراف المستخدم دائناً فقط.
            lines: [
              ('credit',
                  '${edited['counterparty_account'] ?? original['counterparty_account'] ?? ''}',
                  (edited['amount_minor'] as num).toInt()),
            ],
          ),
          'supersedes': original['id'],
        };
      case 'manual_sales_posting':
        final lines = <SalesLineInput>[
          for (final line in (edited['lines'] as List? ?? []).whereType<Map>())
            SalesLineInput(
              productId: '${line['product_id']}',
              quantity: (line['quantity'] as num).toInt(),
              unitCost: (line['unit_cost'] as num).toInt(),
              discountBp: (line['discount_bp'] as num?)?.toInt() ?? 0,
              taxBp: (line['tax_bp'] as num?)?.toInt() ?? 0,
            ),
        ];
        final posted = SalesPostingEngine(store).postInvoice(
          invoiceId: newOperationId,
          actor: actor,
          companyId: company,
          customerId: '${original['customer_id'] ?? ''}',
          customerName: '${original['customer_name'] ?? ''}',
          warehouseId:
              '${edited['warehouse_id'] ?? original['warehouse_id'] ?? ''}',
          currency: '${edited['currency'] ?? original['currency']}',
          rateMicro: (edited['rate_micro'] as num?)?.toInt() ?? 1000000,
          lines: lines,
          cash: '${original['payment_method'] ?? 'credit'}' == 'cash',
          at: at,
        );
        return {
          'invoice_id': posted.invoiceId,
          'total': posted.total,
          'currency': posted.currency,
          'entry_id': posted.entry.id,
          'supersedes': original['id'],
          'status': 'posted',
        };
      case 'manual_journal':
        // القيد اليدوي: إعادة ترحيل بنفس الأسطر تحت معرّف جديد — القيد
        // الأصلي يبقى (غير قابل للكتابة) وقيد الإلغاء صادر قبله.
        final newId = '${original['id']}-r2';
        if (store.get('catalog_journal_entry', newId) != null) {
          throw StateError('document_already_revised');
        }
        LocalSalesAccounting(store).post(
          JournalEntry(
            id: newId,
            companyId: company,
            currency: '${edited['currency'] ?? original['currency']}',
            memo: '${edited['memo'] ?? original['memo'] ?? ''}',
            bookedAt: at,
            lines: [
              for (final line
                  in (edited['lines'] as List? ?? []).whereType<Map>())
                JournalLine(
                  account: '${line['account']}',
                  debit: (line['debit'] as num?)?.toInt() ?? 0,
                  credit: (line['credit'] as num?)?.toInt() ?? 0,
                ),
            ],
          ),
        );
        return {
          'entry_id': newId,
          'supersedes': original['id'],
          'status': 'posted',
        };
      default:
        throw StateError('revision_kind_unknown');
    }
  }

  /// أحدث سجل ساري للمستند بعد إعادة الترحيل (بمعرّف -r2 أو الأصلي).
  Map<String, dynamic>? latestRow(String kind, String company, String operationId) {
    if (kind == 'manual_journal') {
      return store.get('catalog_journal_entry', '$operationId-r2') ??
          store.get('catalog_journal_entry', operationId);
    }
    final candidate = store.get(kind, '$company:$operationId-r2');
    if (candidate != null) return candidate;
    return store.get(kind, '$company:$operationId');
  }

  /// التعديل كوحدة واحدة: يرمي أي خطأ قبل الالتزام فيرجع كل شيء.
  Map<String, dynamic> revise({
    required String kind,
    required String company,
    required String operationId,
    required Map<String, dynamic> edited,
    required String actorId,
    required String actorName,
    required bool isWorkspaceOwner,
    required bool hasCompaniesManage,
    DateTime? at,
  }) =>
      store.database.transaction(() {
        _assertEditor(
          isWorkspaceOwner: isWorkspaceOwner,
          hasCompaniesManage: hasCompaniesManage,
        );
        final row = store.get(
          _registerType(kind),
          _docRef(
            kind: kind,
            company: company,
            operationId: operationId,
          ),
        );
        if (row == null) throw StateError('document_not_found');
        if ('${row['status'] ?? 'posted'}' != 'posted') {
          throw StateError('document_not_posted');
        }
        if (kind == 'manual_sales_posting' &&
            hasLaterStockMoves(company, operationId, row)) {
          // حجب مؤقت مُفسَّر: توجد حركة مخزنية لاحقة تمنع التعديل.
          throw StateError('sales_invoice_has_later_stock_moves');
        }
        final before = {
          'amount_minor': row['amount_minor'],
          'currency': row['currency'],
          'payee_name': row['payee_name'],
          'payer_name': row['payer_name'],
          'reference': row['reference'],
          'memo': row['memo'],
        };
        final entryId = _journalId(
          kind: kind,
          company: company,
          operationId: operationId,
        );
        final reversalId = _reverse(company, entryId);
        // السجل القديم يُحذف منطقيًا بوسم واضح (سلسلة المستندات محفوظة
        // في audit_event وsupersedes داخل السجل الجديد).
        if (kind != 'manual_journal') {
          // قيد manual_journal غير قابل للحذف بالتصميم (immutable) — يبقى
          // ظاهرًا في التقارير مع قيد الإلغاء والقيد الجديد خلفه.
          store.remove(
            kind,
            '$company:$operationId',
            operationId: 'rev-del:$company:$kind:$operationId',
            payload: {...row, 'status': 'unposted_for_edit'},
          );
        }
        final newOperationId = '$operationId-r2';
        final reposted = _repost(
          kind: kind,
          company: company,
          newOperationId: newOperationId,
          actor: actorId,
          original: row,
          edited: edited,
          at: at ?? DateTime.now().toUtc(),
        );
        // R163: ختم «آخر تعديل» على سجل المستند الجديد — يظهر في الشاشة
        // وسجل التدقيق معًا.
        final modifiedAt = DateTime.now().toUtc().toIso8601String();
        final newDocRef = kind == 'manual_journal'
            ? '${row['id']}-r2'
            : '$company:$newOperationId';
        final newDocType = _registerType(kind);
        final savedDoc = store.get(newDocType, newDocRef);
        if (savedDoc != null) {
          store.put(
            type: newDocType,
            id: newDocRef,
            payload: {
              ...savedDoc,
              'last_modified_at': modifiedAt,
              'last_modified_by': actorId,
              'last_modified_by_name': actorName,
            },
          );
        }
        store.put(
          type: 'audit_event',
          id: 'revision:$company:$kind:$operationId',
          payload: {
            'actor_id': actorId,
            'actor_name': actorName,
            'company_id': company,
            'action': 'document_revision',
            'document_type': kind,
            'document_id': '$company:$operationId',
            'reversal_entry_id': reversalId,
            'new_document_id': newDocRef,
            'at': modifiedAt,
            'last_modified_at': modifiedAt,
            'before': before,
            'after': {
              'amount_minor': edited['amount_minor'],
              'currency': edited['currency'],
              'payee_name': edited['payee_name'],
              'payer_name': edited['payer_name'],
              'reference': edited['reference'],
              'memo': edited['memo'],
            },
          },
        );
        return reposted;
      });
}
