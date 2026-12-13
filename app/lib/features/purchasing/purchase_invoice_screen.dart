import '../../core/widgets/header_tools.dart';
import '../search/search_select.dart';
import '../../core/formatting/financial_numbers.dart';
import '../../core/widgets/currency_selector.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import 'local_purchase_posting_repository.dart';
import '../account/currency_settings_models.dart';
import '../../core/localization/app_strings.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../accounting/local_journal.dart';
import '../catalog/catalog_repository.dart';
import 'purchase_posting.dart';
import 'purchase_currency_selection.dart';
import 'purchasing_repository.dart';

part 'purchase_invoice_fields.dart';
part 'purchase_invoice_totals.dart';
part 'purchase_invoice_supplier.dart';
part 'purchase_invoice_lifecycle.dart';

/// شاشة فاتورة المشتريات المتقدمة: مربوط بالمورد وحسابه، والأصناف، والمخزن،
/// والعملة وسعر الصرف، ودليل الحسابات، مع معاينة القيد قبل الترحيل.
/// تعمل أيضًا كشاشة مردود مرتبط بفاتورة أصلية.
class PurchaseInvoiceScreen extends ConsumerStatefulWidget {
  const PurchaseInvoiceScreen({
    super.key,
    this.linkedOrderId,
    this.returnAgainstInvoiceId,
  });

  /// معرّف أمر الشراء القادم من السحابة، يُربط بالفاتورة المحلية.
  final String? linkedOrderId;

  /// إذا مُرّر، تعمل الشاشة كمردود على هذه الفاتورة المحلية.
  final String? returnAgainstInvoiceId;

  @override
  ConsumerState<PurchaseInvoiceScreen> createState() =>
      _PurchaseInvoiceScreenState();
}

class _LineDraft {
  String? productId;
  final TextEditingController qty = TextEditingController();
  final TextEditingController cost = TextEditingController();
  final TextEditingController discountBp = TextEditingController();
  final TextEditingController taxBp = TextEditingController();

  void dispose() {
    qty.dispose();
    cost.dispose();
    discountBp.dispose();
    taxBp.dispose();
  }
}

class _PurchaseInvoiceScreenState extends ConsumerState<PurchaseInvoiceScreen> {
  final GlobalKey<FormState> _form = GlobalKey<FormState>();
  final List<_LineDraft> _lines = <_LineDraft>[];
  final TextEditingController _rate = TextEditingController(text: '1');
  final TextEditingController _reference = TextEditingController();

  final _refundReference = TextEditingController();
  final _refundRate = TextEditingController(text: '1');
  String? _refundAccount;

  String? _supplierId;
  String? _warehouseId;
  String? _currency;
  String? _paymentAccount;
  bool _cash = false;
  bool _posting = false;
  bool _reviewing = false;
  bool _prefilled = false;
  int _scopeGeneration = 0;
  String? _postingKey;
  String? _scopeCompany;
  List<Future<dynamic>>? _formSources;
  Future<List<dynamic>>? _formData;

  Future<List<dynamic>> _loadFormData(String company) {
    final sources = <Future<dynamic>>[
      ref.watch(purchasingPartnersProvider(company).future),
      ref.watch(warehousesProvider(company).future),
      ref.watch(currenciesProvider.future),
      ref.watch(localDatabaseProvider.future),
    ];
    if (_formSources == null ||
        List.generate(
          sources.length,
          (i) => i,
        ).any((i) => !identical(sources[i], _formSources![i]))) {
      _formSources = sources;
      _formData = Future.wait<dynamic>([
        sources[0],
        sources[1],
        sources[2],
        sources[3].then((dynamic db) => LocalEntityStore(db as dynamic)),
      ]);
    }
    return _formData!;
  }

  void _refreshState(VoidCallback change) => setState(change);

  bool get isReturn => widget.returnAgainstInvoiceId != null;

  Future<void> _reviewPosting(
    String company,
    LocalEntityStore store,
    List<PurchaseLineInput> inputs,
    CurrencyUnit currency,
    PurchasePosting preview,
  ) async {
    if (_reviewing || _posting || !(_form.currentState?.validate() ?? false)) {
      return;
    }
    if (_supplierId == null || _warehouseId == null) {
      _dialog('أكمل المورد والمخزن والبنود الصالحة.');
      return;
    }
    final s = context.strings;
    final generation = _scopeGeneration;
    final actor = ref.read(sessionProvider).asData?.value;
    _reviewing = true;
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(
            s.isArabic ? 'مراجعة قبل الترحيل' : 'Review before posting',
          ),
          content: Text(
            '${s.isArabic ? 'إجمالي المستند' : 'Document total'}: '
            '${FinancialNumbers.formatMinor(preview.total, currency.minorUnit)} '
            '${currency.code}',
          ),
          actions: [
            TextButton.icon(
              onPressed: () => Navigator.pop(dialog, false),
              icon: const Icon(Icons.edit_outlined),
              label: Text(s.isArabic ? 'تعديل' : 'Edit'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(s.isArabic ? 'تأكيد الترحيل' : 'Confirm posting'),
            ),
          ],
        ),
      );
      if (confirmed != true ||
          !mounted ||
          generation != _scopeGeneration ||
          ref.read(selectedCompanyProvider) != company ||
          !identical(ref.read(sessionProvider).asData?.value, actor)) {
        return;
      }
      await _submit(
        company,
        store,
        inputs,
        currency.code,
        s,
        preview.financialFingerprint,
      );
    } finally {
      _reviewing = false;
    }
  }

  @override
  void initState() {
    super.initState();
    _lines.add(_LineDraft());
  }

  @override
  void didUpdateWidget(covariant PurchaseInvoiceScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.returnAgainstInvoiceId != widget.returnAgainstInvoiceId ||
        oldWidget.linkedOrderId != widget.linkedOrderId) {
      _resetInvoiceDraft();
    }
  }

  @override
  void dispose() {
    for (final _LineDraft line in _lines) {
      line.dispose();
    }
    _rate.dispose();
    _reference.dispose();
    _refundReference.dispose();
    _refundRate.dispose();
    super.dispose();
  }

  int _rateMicro() {
    try {
      final rate = CurrencyRateValue.fromDecimal(
        FinancialNumbers.normalize(_rate.text),
      );
      final n = BigInt.from(rate.numerator) * BigInt.from(1000000);
      final d = BigInt.from(rate.denominator);
      final value = (n + d ~/ BigInt.two) ~/ d;
      return value > BigInt.zero && value <= BigInt.from(9007199254740991)
          ? value.toInt()
          : 0;
    } on FormatException {
      return 0;
    }
  }

  List<PurchaseLineInput> _collect(int digits) {
    final List<PurchaseLineInput> out = <PurchaseLineInput>[];
    for (final _LineDraft line in _lines) {
      if (line.productId == null) return [];
      final int qty =
          int.tryParse(FinancialNumbers.normalize(line.qty.text)) ?? 0;
      if (qty <= 0 || qty > 1000000) return [];
      if (isReturn) {
        out.add(
          PurchaseLineInput(
            productId: line.productId!,
            quantity: qty,
            unitCost: 0,
          ),
        );
        continue;
      }
      final int cost = _parseMoney(line.cost.text, digits);
      if (cost < 0) return [];
      final grossBig = BigInt.from(qty) * BigInt.from(cost);
      if (grossBig > BigInt.from(9007199254740991)) return [];
      final int gross = grossBig.toInt();
      final int dBp = _parseMoney(line.discountBp.text, 2);
      final int tBp = _parseMoney(line.taxBp.text, 2);
      if (dBp < 0 || dBp > 10000 || tBp < 0 || tBp > 10000) return [];
      out.add(
        PurchaseLineInput(
          productId: line.productId!,
          quantity: qty,
          unitCost: cost,
          discount:
              (BigInt.from(gross) * BigInt.from(dBp) ~/ BigInt.from(10000))
                  .toInt(),
          taxBp: tBp,
        ),
      );
    }
    return out;
  }

  Map<String, dynamic>? _findInvoice(
    dynamic store,
    String companyId,
    String invoiceId,
  ) {
    return store.get(PurchasePostingEngine.invoiceType, '$companyId:$invoiceId')
        as Map<String, dynamic>?;
  }

  List<Map<String, dynamic>> _asLines(Object? raw) {
    final List<dynamic> list = (raw as List?) ?? const <dynamic>[];
    return list
        .whereType<Map>()
        .map((Map e) => e.cast<String, dynamic>())
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final dynamic session = ref.watch(sessionProvider).asData?.value;
    final String? companyId = ref.watch(selectedCompanyProvider);
    if (_scopeCompany != companyId) {
      final hadScope = _scopeCompany != null;
      _scopeCompany = companyId;
      if (hadScope) _resetInvoiceDraft();
    }
    if (session == null) {
      return Scaffold(
        appBar: AppBar(
          actions: const [HeaderTools()],
          title: Text(s.purchasing),
        ),
        body: Center(child: Text(s.signIn)),
      );
    }
    final bool allowed =
        companyId != null &&
        session.hasPermissionFor(companyId, 'purchasing:write');
    if (!allowed) {
      return Scaffold(
        appBar: AppBar(
          actions: const [HeaderTools()],
          title: Text(s.purchasing),
        ),
        body: Center(child: Text(s.permissionDenied)),
      );
    }
    if (isReturn) _prefillReturn();
    return Scaffold(
      appBar: AppBar(
        actions: const [HeaderTools()],
        title: Text(isReturn ? s.returnGoods : 'فاتورة مشتريات'),
      ),
      body: FutureBuilder<List<dynamic>>(
        future: _loadFormData(companyId),
        builder: (BuildContext context, AsyncSnapshot<List<dynamic>> snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(child: Text('${snap.error}'));
          }
          final List<Map<String, dynamic>> partners = (snap.data![0] as List)
              .cast<Map<String, dynamic>>();
          final List<StoreWarehouse> warehouses = (snap.data![1] as List)
              .cast<StoreWarehouse>();
          final List<CurrencyUnit> currencies = (snap.data![2] as List)
              .cast<CurrencyUnit>();
          final store = snap.data![3] as LocalEntityStore;
          final CurrencyUnit? active = resolvePurchaseCurrency(
            selected: _currency,
            company: (store.get('company', companyId) as Map?)
                ?.cast<String, dynamic>(),
            registered: currencies,
            allowCompanyDefault: !isReturn,
          );
          if (active == null) {
            return Center(
              child: Text(
                s.isArabic
                    ? 'راجع تسجيل عملة الشركة أو عملة الفاتورة الأصلية قبل المتابعة.'
                    : 'Register the company or original invoice currency before continuing.',
              ),
            );
          }
          _currency ??= active.code;
          final int digits = active.minorUnit;
          final List<PurchaseLineInput> inputs = _collect(digits);
          PurchasePosting? preview;
          PurchaseAccounts? accounts;
          String? previewError;
          try {
            final PurchasePostingEngine engine = PurchasePostingEngine(store);
            accounts = engine.accountsFor(companyId);
            if (inputs.isNotEmpty && _rateMicro() > 0) {
              preview = isReturn
                  ? engine.previewReturn(
                      invoiceId: widget.returnAgainstInvoiceId!,
                      companyId: companyId,
                      supplierId: _supplierId ?? '',
                      warehouseId: _warehouseId ?? '',
                      currency: active.code,
                      lines: inputs,
                      rateMicro: _rateMicro(),
                      linkedFinancialReturn: true,
                      refundAccount: _refundAccount ?? '',
                      refundReference: _refundReference.text,
                      refundRateMicro: _refundRateMicro(),
                    )
                  : engine.previewInvoice(
                      companyId: companyId,
                      currency: active.code,
                      lines: inputs,
                      rateMicro: _rateMicro(),
                      cash: _cash,
                      supplierId: _supplierId,
                      paymentAccount: _paymentAccount,
                    );
            }
          } on StateError catch (error) {
            previewError = _message(error.message);
          }
          return Form(
            key: _form,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: <Widget>[
                _headerCard(
                  partners,
                  warehouses,
                  currencies,
                  s,
                  store,
                  companyId,
                  accounts,
                ),
                const SizedBox(height: 12),
                _linesCard(companyId, store, currencies, digits, s),
                const SizedBox(height: 12),
                _totalsCard(preview, active, digits, s, previewError),
                const SizedBox(height: 12),
                if (preview != null)
                  _journalCard(preview, store, companyId, active, s),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _posting || preview == null
                      ? null
                      : () => _reviewPosting(
                          companyId,
                          store,
                          inputs,
                          active,
                          preview!,
                        ),
                  icon: const Icon(Icons.check_circle_outline),
                  label: Text(
                    _posting
                        ? 'جارٍ الترحيل…'
                        : isReturn
                        ? (s.isArabic ? 'مراجعة المردود' : 'Review return')
                        : (s.isArabic ? 'مراجعة الفاتورة' : 'Review invoice'),
                  ),
                ),
                const SizedBox(height: 40),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// واجهة قراءة موحّدة للقيد حتى تُعرض المعاينة والمرحّل بنفس الشكل.
class JournalLikeEntry {
  const JournalLikeEntry(this.lines, this.totalDebit, this.totalCredit);
  final List<JournalLine> lines;
  final int totalDebit;
  final int totalCredit;
}

class _AsEntry extends JournalLikeEntry {
  _AsEntry(dynamic entry)
    : super(
        (entry.lines as List).cast<JournalLine>(),
        entry.totalDebit as int,
        entry.totalCredit as int,
      );
}
