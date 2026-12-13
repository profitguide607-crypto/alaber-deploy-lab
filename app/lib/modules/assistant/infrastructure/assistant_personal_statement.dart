import '../../../core/database/local_entity_store.dart';
import '../../../features/accounting/default_chart_of_accounts.dart';
import '../../../features/catalog/engine/catalog_stock.dart';
import '../../../features/reports/customer_statement_evidence.dart';
import '../domain/assistant_contracts.dart';

/// Self-service only: identity is the recorded owner, never a phone/email match
/// or customer ID supplied in chat. Uses the existing immutable evidence reader.
class AssistantPersonalStatement {
  const AssistantPersonalStatement(this.store, this.scope, this.current);
  final LocalEntityStore store;
  final AssistantScope scope;
  final AssistantScopeGuard current;

  List<AssistantRecord> read() {
    if (!current(scope) ||
        scope.guest ||
        !scope.permissions.contains('orders:read')) {
      return const [];
    }
    final customers = store
        .list('customer')
        .where(
          (r) =>
              r['company_id'] == scope.company &&
              r['owner_account_id'] == scope.user,
        )
        .take(3)
        .toList();
    if (customers.isEmpty) {
      return [
        AssistantRecord(
          id: 'guide:self-statement-unlinked-v1',
          company: scope.company,
          kind: AssistantRecordKind.guide,
          approved: true,
          title: 'كشف حسابك الشخصي',
          text: 'لا يوجد سجل عميل موثق مرتبط بهوية حسابك في هذه الشركة. لا يكفي تشابه الاسم أو الهاتف. راجع المالية لربط الحساب وفق إجراء معتمد؛ لن أعرض كشف عميل آخر أو أمنحك صلاحية محاسبية عامة.',
        ),
      ];
    }
    final accounts = store
        .list('ledger_account')
        .where((r) => r['_company'] == scope.company)
        .toList();
    final primary = accounts
        .where((r) => r['role'] == ChartRole.receivableGeneral)
        .toList();
    if (primary.length != 1) {
      throw StateError('self_statement_control_account_requires_review');
    }
    final records = <AssistantRecord>[];
    for (final person in customers) {
      final id = '${person['id'] ?? ''}';
      if (id.isEmpty) throw StateError('self_statement_customer_invalid');
      final custody = store
          .list('local_sales_invoice')
          .where(
            (r) => r['company_id'] == scope.company && r['customer_id'] == id,
          )
          .map((r) => '${r['custody_account_code'] ?? ''}')
          .where((v) => v.isNotEmpty)
          .toSet();
      final extra = accounts
          .where(
            (r) =>
                r['role'] == ChartRole.customerCredits ||
                r['role'] == 'customer_advances' ||
                custody.contains(r['code']),
          )
          .map((r) => '${r['code']}')
          .toSet();
      final until = DateTime.now().toUtc();
      final evidence = CustomerStatementEvidence.read(
        entries: store.list(StockBook.journalType),
        company: scope.company,
        customer: id,
        account: '${primary.single['code']}',
        additionalAccounts: extra,
        from: DateTime.utc(1970),
        until: until,
      );
      final code = evidence['currency'];
      final noEntries = evidence['source_journal_count'] == 0;
      String body;
      if (noEntries) {
        body = 'لا قيود عميل مثبتة ضمن المصدر الحالي؛ لا يعني ذلك اعتماد تسوية أو إثبات سداد خارج النظام.';
      } else if (code is! String || !RegExp(r'^[A-Z]{3}$').hasMatch(code)) {
        throw StateError('self_statement_currency_requires_review');
      } else {
        // Preserve the existing journal response units; do not invent an FX
        // conversion or divide natural journal units by a guessed precision.
        body =
            'كشف قراءة من القيود المثبتة حتى ${until.toIso8601String()}. العملة: $code.\n'
            'رصيد البداية: ${evidence['openingBalanceMinor']}؛ مدين: ${evidence['totalDebitMinor']}؛ دائن: ${evidence['totalCreditMinor']}؛ '
            'الرصيد الختامي بوحدات مصدر التقرير: ${evidence['closingBalanceMinor']}.\n'
            'عدد سجلات المصدر: ${evidence['source_journal_count']}. هذا ليس اعتماد مصالحة أو إيصال دفع جديد.';
      }
      records.add(
        AssistantRecord(
          id: 'personal:statement:$id',
          company: scope.company,
          user: scope.user,
          kind: AssistantRecordKind.personal,
          approved: true,
          currency: code is String ? code : null,
          title: 'كشف حسابك: ${person['name'] ?? person['display_name'] ?? id}',
          text: body,
        ),
      );
    }
    return current(scope) ? records : const [];
  }
}
