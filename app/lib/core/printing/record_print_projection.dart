import '../database/local_entity_store.dart';
import '../formatting/financial_numbers.dart';
import '../../features/catalog/engine/catalog_stock.dart';
import '../../features/purchasing/purchase_posting.dart';
import 'document_snapshot.dart';

/// Read-only adapters over stored records. No posting, cache, FX or totals math.
class RecordPrintProjection {
  const RecordPrintProjection(this.store, this.company);
  final LocalEntityStore store;
  final String company;

  static bool owned(Map row, String company) {
    final owners = [
      row['company_id'],
      row['_company'],
      row['companyId'],
    ].where((v) => v != null).toList();
    return company.isNotEmpty &&
        owners.isNotEmpty &&
        owners.every((v) => v == company);
  }

  static int integer(Object? value) {
    if (value is! int || value.abs() > 9007199254740991) {
      throw StateError('print_integer_required');
    }
    return value;
  }

  String money(Object? value, String currency) {
    final unit = store.get('currency', currency)?['minor_unit'];
    if (!RegExp(r'^[A-Z]{3}$').hasMatch(currency) ||
        unit is! int ||
        unit < 0 ||
        unit > 4) {
      throw StateError('print_currency_unit_required');
    }
    return '${FinancialNumbers.formatMinor(integer(value), unit)} $currency';
  }

  String get companyName {
    final row = store.get('company', company);
    if (row == null || row['id'] != company) {
      throw StateError('print_company_required');
    }
    for (final key in ['name_ar', 'name_en']) {
      final name = row[key];
      if (name is String && name.trim().isNotEmpty) return name.trim();
    }
    throw StateError('print_company_name_required');
  }

  /// Company logo uploaded from company settings (data URI only, size-capped).
  String? get logoBase64 {
    final row = store.get('company', company);
    final ref = row?['logo_url'] ?? row?['logoUrl'];
    if (ref is String &&
        ref.length <= 5600000 &&
        RegExp(r'^data:image/(png|jpeg);base64,').hasMatch(ref)) {
      return ref;
    }
    return null;
  }

  Map<String, dynamic> record(String type, String key) {
    final row = store.get(type, key);
    if (row == null || !owned(row, company)) {
      throw StateError('print_record_scope_invalid');
    }
    return Map<String, dynamic>.from(row);
  }

  Map<String, dynamic> _journal(Map row) {
    final journal = record(StockBook.journalType, '${row['journal_id']}');
    if (journal['immutable'] != true) {
      throw StateError('print_posted_journal_required');
    }
    return journal;
  }

  DocumentSnapshot purchase(String id, {bool returned = false}) {
    final row = record(
      returned
          ? PurchasePostingEngine.returnType
          : PurchasePostingEngine.invoiceType,
      '$company:$id',
    );
    final journal = _journal(row);
    if (row['id'] != id ||
        row['status'] != 'posted' ||
        journal['currency'] != row['functional_currency']) {
      throw StateError('print_purchase_basis_invalid');
    }
    final currency = '${row['currency']}';
    final lines = row['lines'];
    if (lines is! List || lines.any((v) => v is! Map)) {
      throw StateError('print_lines_invalid');
    }
    final suppliers = store
        .list('supplier_partner')
        .where((r) => owned(r, company) && r['id'] == row['supplier_id'])
        .toList();
    final supplier = suppliers.length == 1
        ? '${suppliers.single['display_name'] ?? row['supplier_id']}'
        : '${row['supplier_id']}';
    return DocumentSnapshot(
      title: returned ? 'مردود مشتريات' : 'فاتورة مشتريات محلية',
      companyName: companyName,
      logoBase64: logoBase64,
      identity: id,
      amount: money(row['total_minor'], currency),
      amountCaption: 'إجمالي المستند',
      fields: [
        ('رقم المستند', id),
        ('المورد', supplier),
        ('التاريخ', '${row['created_at'] ?? row['at'] ?? '—'}'),
        ('الحالة', 'محفوظ ومرحل محليًا'),
        if (returned) ('الفاتورة الأصلية', '${row['invoice_id']}'),
        ('العملة', currency),
        ('مرجع القيد', '${row['journal_id']}'),
      ],
      sections: [
        for (var i = 0; i < lines.length; i++)
          (
            'الصنف ${i + 1}',
            [
              ('الصنف (مرجع)', '${(lines[i] as Map)['product_id']}'),
              ('الكمية', '${integer((lines[i] as Map)['quantity'])}'),
              ('سعر الوحدة', money((lines[i] as Map)['unit_cost'], currency)),
              ('الصافي', money((lines[i] as Map)['net_minor'], currency)),
              ('الضريبة', money((lines[i] as Map)['tax_minor'], currency)),
            ],
          ),
        (
          'الإجماليات',
          [
            ('الصافي', money(row['subtotal_minor'], currency)),
            ('الضريبة', money(row['tax_minor'], currency)),
            ('الإجمالي', money(row['total_minor'], currency)),
          ],
        ),
      ],
      notice:
          'نسخة من المستند المحفوظ محليًا؛ لا تمثل تصديقًا ضريبيًا خارجيًا.',
    );
  }

  DocumentSnapshot voucher(String id) {
    final row = record('receipt_voucher', '$company:$id');
    final journal = _journal(row);
    final currency = '${row['currency']}';
    if (row['id'] != id ||
        journal['currency'] != currency ||
        journal['total_debit'] != row['amount_minor'] ||
        journal['total_credit'] != row['amount_minor']) {
      throw StateError('print_voucher_evidence_invalid');
    }
    return DocumentSnapshot(
      title: 'سند قبض',
      companyName: companyName,
      logoBase64: logoBase64,
      identity: '${row['voucher_number'] ?? id}',
      amount: money(row['amount_minor'], currency),
      amountCaption: 'مبلغ السند',
      fields: [
        ('رقم السند', '${row['voucher_number'] ?? id}'),
        ('التاريخ', '${row['at']}'),
        ('الدافع', '${row['payer_name'] ?? '—'}'),
        (
          'الحساب المستلم',
          '${row['destination_label'] ?? row['destination_account'] ?? '—'}',
        ),
        (
          'المرجع',
          '${row['reference'] ?? row['invoice_number'] ?? row['invoice_id'] ?? '—'}',
        ),
        ('البيان', '${row['memo'] ?? ''}'),
        ('مرجع القيد', '${row['journal_id']}'),
      ],
      notice:
          'نسخة من سند القبض والقيد المحفوظين.',
    );
  }

  /// سند صرف: نسخة مطبوعة من السند والقيد المحفوظين (نفس قواعد
  /// سند القبض — تقرأ من نوع payment_voucher وتتحقق من توازن القيد).
  DocumentSnapshot paymentVoucher(String id) {
    final row = record('payment_voucher', '$company:$id');
    final journal = _journal(row);
    final currency = '${row['currency']}';
    if (row['id'] != id ||
        journal['currency'] != currency ||
        journal['total_debit'] != row['amount_minor'] ||
        journal['total_credit'] != row['amount_minor']) {
      throw StateError('print_voucher_evidence_invalid');
    }
    return DocumentSnapshot(
      title: 'سند صرف',
      companyName: companyName,
      logoBase64: logoBase64,
      identity: '${row['voucher_number'] ?? id}',
      amount: money(row['amount_minor'], currency),
      amountCaption: 'مبلغ السند',
      fields: [
        ('رقم السند', '${row['voucher_number'] ?? id}'),
        ('التاريخ', '${row['at']}'),
        ('المستفيد', '${row['payee_name'] ?? '—'}'),
        (
          'مصدر النقد',
          '${row['source_label'] ?? row['source_account'] ?? '—'}',
        ),
        ('المرجع', '${row['reference'] ?? '—'}'),
        ('البيان', '${row['memo'] ?? ''}'),
        ('مرجع القيد', '${row['journal_id']}'),
      ],
      notice:
          'نسخة من سند الصرف والقيد المحفوظين.',
    );
  }

  DocumentSnapshot journal(String id) {
    final row = record(StockBook.journalType, id);
    final currency = '${row['currency']}';
    if (row['id'] != id || row['immutable'] != true || row['lines'] is! List) {
      throw StateError('print_journal_review_required');
    }
    return DocumentSnapshot(
      title: 'نسخة قيد محاسبي',
      companyName: companyName,
      logoBase64: logoBase64,
      identity: id,
      fields: [
        ('رقم القيد', id),
        ('التاريخ', '${row['booked_at']}'),
        ('البيان', '${row['memo'] ?? ''}'),
        ('العملة', currency),
      ],
      sections: [
        for (final line in (row['lines'] as List).whereType<Map>())
          (
            'الحساب ${line['account']}',
            [
              ('مدين', money(line['debit'], currency)),
              ('دائن', money(line['credit'], currency)),
              ('البيان', '${line['memo'] ?? ''}'),
            ],
          ),
        (
          'إجماليات القيد',
          [
            ('مدين', money(row['total_debit'], currency)),
            ('دائن', money(row['total_credit'], currency)),
            (
              'التوازن',
              row['total_debit'] == row['total_credit']
                  ? 'متوازن'
                  : 'غير متوازن — يحتاج مراجعة',
            ),
          ],
        ),
      ],
      notice:
          'نسخة من القيد المحفوظ؛ الطباعة لا تنشئ حركة أو تغييرًا في الأرصدة.',
    );
  }

  DocumentSnapshot salesReturn(String id) {
    final row = record('sales_return', '$company:$id');
    final invoice = record(
      'local_sales_invoice',
      '$company:${row['order_id']}',
    );
    final currency = '${invoice['currency']}';
    if (row['id'] != id ||
        (row['currency'] != null && row['currency'] != currency)) {
      throw StateError('print_sales_return_scope_invalid');
    }
    final posted = row['status'] == 'posted';
    return DocumentSnapshot(
      title: 'إشعار مرتجع مبيعات',
      companyName: companyName,
      logoBase64: logoBase64,
      identity: id,
      amount: money(row['amount_minor'], currency),
      amountCaption: 'قيمة المرتجع المسجلة',
      fields: [
        ('رقم المرتجع', id),
        ('الفاتورة الأصلية', '${invoice['invoice_number']}'),
        ('التاريخ', '${row['created_at']}'),
        (
          'الحالة',
          posted ? 'مستلم ومرحل محليًا' : 'بانتظار المستودع — غير مرحل',
        ),
        ('السبب', '${row['reason'] ?? ''}'),
      ],
      sections: [
        for (final line in (row['lines'] as List).whereType<Map>())
          (
            'مرجع الصنف ${line['variant_id'] ?? line['variantId'] ?? line['product_id'] ?? ''}',
            [
              ('الكمية', '${integer(line['quantity'])}'),
              ('القيمة المسجلة', money(line['amount_minor'], currency)),
            ],
          ),
        (
          'الإجماليات المسجلة',
          [
            ('إجمالي المرتجع', money(row['amount_minor'], currency)),
            ('الضريبة', money(row['tax_minor'], currency)),
          ],
        ),
      ],
      notice:
          'نسخة من المرتجع وحالته المحفوظة.',
    );
  }
}
