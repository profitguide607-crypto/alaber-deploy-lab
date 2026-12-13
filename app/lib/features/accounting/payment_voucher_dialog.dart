part of 'payment_voucher_screen.dart';

/// حوار سند صرف متعدد الأطراف: عدّة حسابات مدين/دائن من دليل الحسابات،
/// مصدر النقد دائن تلقائياً بالفرق، وموازنة إجمالية إلزامية قبل الحفظ.
class _PaymentDialog extends ConsumerStatefulWidget {
  const _PaymentDialog({
    required this.company,
    required this.accounts,
    required this.currencies,
    required this.store,
    required this.actor,
  });
  final String company;
  final List<Map<String, dynamic>> accounts;
  final List<Map<String, dynamic>> currencies;
  final LocalEntityStore store;
  final String actor;

  @override
  ConsumerState<_PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends ConsumerState<_PaymentDialog> {
  final _payee = TextEditingController();
  final _reference = TextEditingController();
  String? _role;
  // V2: نوع السند — نقدًا (صناديق فقط) أو شيك/تحويل (بنوك ومحافظ فقط)
  _VoucherKind _kind = _VoucherKind.cash;
  String? _currency;
  // R144: سطر أطراف واحد افتراضيًا — الحقل المكرر (سطر الحساب الثاني)
  // مخفي بدل حقلين متطابقين، والمبلغ يبقى كما هو، ويمكن إضافة أطراف
  // إضافية عبر «إضافة حساب» دون تغيير الترحيل أو الطباعة أو قاعدة البيانات.
  final List<_PvLine> _lines = [_PvLine()];
  final _operationId = 'pvd-${DateTime.now().toUtc().microsecondsSinceEpoch}';
  final DateTime _date = DateTime.now();
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _role = '${widget.accounts.first['role']}';
    if (widget.currencies.isNotEmpty) {
      _currency =
          '${widget.currencies.first['code'] ?? widget.currencies.first['id']}';
    }
  }

  List<Map<String, dynamic>> get _payees =>
      PaymentVoucherService(widget.store).payeeAccounts(
        widget.company,
        _currency ?? '',
      );

  ({int debit, int credit}) get _totals {
    var debit = 0, credit = 0;
    for (final l in _lines) {
      final a = int.tryParse(l.amount) ?? 0;
      if (l.side == _PvSide.debit) {
        debit += a;
      } else {
        credit += a;
      }
    }
    return (debit: debit, credit: credit);
  }

  // V2: نقدًا = الصناديق النقدية فقط؛ شيك/تحويل = البنوك والمحافظ فقط.
  bool _kindMatches(Map<String, dynamic> a) {
    final role = '${a['role']}';
    const cashRoles = <String>{ChartRole.cashDrawer, ChartRole.codCollection};
    const transferRoles = <String>{
      ChartRole.bank1,
      ChartRole.bank2,
      ChartRole.wallet1,
      ChartRole.wallet2,
      ChartRole.wallet3,
    };
    return _kind == _VoucherKind.cash
        ? cashRoles.contains(role)
        : transferRoles.contains(role);
  }

  @override
  Widget build(BuildContext context) {
    final payees = _payees;
    final totals = _totals;
    return AlertDialog(
      title: const Text('سند صرف مستقل'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // V2: نوع السند يحدد وعاء النقد المتاح — نقدًا: الصناديق فقط،
              // شيك/تحويل: البنوك والمحافظ فقط. الحقل إلزامي دائماً.
              SegmentedButton<_VoucherKind>(
                segments: const [
                  ButtonSegment(
                    value: _VoucherKind.cash,
                    label: Text('نقدًا'),
                    icon: Icon(Icons.payments_outlined, size: 18),
                  ),
                  ButtonSegment(
                    value: _VoucherKind.transfer,
                    label: Text('شيك أو تحويل'),
                    icon: Icon(Icons.account_balance_outlined, size: 18),
                  ),
                ],
                selected: {_kind},
                onSelectionChanged: (k) => setState(() {
                  _kind = k.first;
                  final allowed = widget.accounts
                      .where(_kindMatches)
                      .map((a) => '${a['role']}')
                      .toSet();
                  if (!allowed.contains(_role)) {
                    _role = allowed.isEmpty ? null : allowed.first;
                  }
                }),
              ),
              DropdownButtonFormField<String>(
                initialValue: _role,
                decoration: const InputDecoration(labelText: 'مصدر النقد'),
                items: [
                  for (final a in widget.accounts.where(_kindMatches))
                    DropdownMenuItem(
                      value: '${a['role']}',
                      child: Text(
                        PaymentVoucherService.accountLabel(
                          widget.store,
                          widget.company,
                          '${a['role']}',
                        ),
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _role = v),
              ),
              DropdownButtonFormField<String>(
                initialValue: _currency,
                decoration: const InputDecoration(labelText: 'العملة'),
                items: [
                  for (final c in widget.currencies)
                    DropdownMenuItem(
                      value: '${c['code'] ?? c['id']}',
                      child: Text('${c['code'] ?? c['id']}'),
                    ),
                ],
                onChanged: (v) => setState(() => _currency = v),
              ),
              const SizedBox(height: 8),
              // — سطور الأطراف: مدين أو دائن من دليل الحسابات —
              for (var i = 0; i < _lines.length; i++)
                _lineCard(payees, i),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => setState(() => _lines.add(_PvLine())),
                  icon: const Icon(Icons.add),
                  label: const Text('اضافة سطر'),
                ),
              ),
              TextField(
                controller: _payee,
                decoration: const InputDecoration(labelText: 'اسم المستفيد'),
              ),
              TextField(
                controller: _reference,
                decoration: const InputDecoration(labelText: 'مرجع (اختياري)'),
              ),
              const SizedBox(height: 8),
              // — ملخص الموازنة: مصدر النقد يغطي الفرق دائناً —
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Theme.of(context)
                      .colorScheme
                      .surfaceContainerHighest
                      .withValues(alpha: .4),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('أطراف السند — مدين: ${totals.debit} · دائن: ${totals.credit}'),
                    // R165: التوازن فوري — الطرف الأول مدين إلزامي ومصدر
                    // النقد يُضاف دائناً تلقائياً بالفرق، فبمجرد كتابة
                    // المبلغ يكتمل القيد المتوازن دون إدخال إضافي.
                    Text(
                      'النقدية (دائن تلقائياً): ${totals.debit - totals.credit > 0 ? totals.debit - totals.credit : 0} ${_currency ?? ''}',
                      style: TextStyle(
                        color: const Color(0xFF166534),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      totals.debit == totals.credit
                          ? 'المدين = الدائن ✓'
                          : 'غير متوازن: المدين ≠ الدائن',
                      style: TextStyle(
                        color: totals.debit == totals.credit
                            ? const Color(0xFF166534)
                            : Theme.of(context).colorScheme.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              if (_error != null)
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, false),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: _busy ||
                  totals.debit - totals.credit <= 0 ||
                  payees.isEmpty
              ? null
              : _save,
          child: Text(_busy ? 'جارٍ الحفظ…' : 'حفظ وترحيل'),
        ),
      ],
    );
  }

  Widget _lineCard(List<Map<String, dynamic>> payees, int i) {
    final l = _lines[i];
    // R165 (إصلاح 5): الحساب مخفي على السطر الأول الافتراضي — يُعيَّن
    // تلقائياً أول حساب مستفيد عند الحفظ، والاعتماد في الجانب الدائن
    // على حقل النقدية الإلزامي أعلى الحوار. السطور المضافة (2+) تُظهر
    // منتقي الحساب مع حرية مدين/دائن من الثالث.
    final hideAccount = i == 0;
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          children: [
            // الحساب بسطر مستقل بعرض كامل ليظهر اسم الحساب كاملاً
            // (مخفي على السطر الأول الافتراضي — إصلاح 5).
            if (!hideAccount)
              DropdownButtonFormField<String>(
                initialValue: l.account,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'الحساب (دليل الحسابات)',
                  isDense: true,
                ),
                items: [
                  for (final p in payees)
                    DropdownMenuItem(
                      value: '${p['code']}',
                      child: Text(
                        '${p['name_ar'] ?? p['code']}${p['code'] != null ? ' · ${p['code']}' : ''}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => l.account = v),
              ),
            // المدين/الدائن بجانب المبلغ (تحسين تجربة الشاشات الضيقة)
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: TextEditingController(text: l.amount)
                      ..selection = TextSelection.fromPosition(
                        TextPosition(offset: l.amount.length),
                      ),
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'المبلغ',
                      isDense: true,
                    ),
                    onChanged: (v) => l.amount = v,
                  ),
                ),
                const SizedBox(width: 8),
                // V5: لا تُعرض إرشادات الإلزام — السياسة محاسبية مفروضة
                // في الترحيل (مصدر النقد يُضاف دائناً تلقائياً بالفرق).
                if (i >= 2)
                  SegmentedButton<_PvSide>(
                    segments: const [
                      ButtonSegment(value: _PvSide.debit, label: Text('مدين')),
                      ButtonSegment(value: _PvSide.credit, label: Text('دائن')),
                    ],
                    selected: {l.side},
                    onSelectionChanged: (s) =>
                        setState(() => l.side = s.first),
                  ),
                IconButton(
                  onPressed: _lines.length <= 2
                      ? null
                      : () => setState(() => _lines.removeAt(i)),
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    try {
      setState(() {
        _busy = true;
        _error = null;
      });
      PaymentVoucherService(widget.store).postLines(
        company: widget.company,
        operationId: _operationId,
        currency: _currency ?? '',
        at: _date,
        actor: widget.actor,
        sourceRole: _role ?? ChartRole.cashDrawer,
        payeeName: _payee.text,
        reference: _reference.text,
        lines: [
          for (final l in _lines)
            if ((int.tryParse(l.amount) ?? 0) > 0)
              (
                l.side == _PvSide.debit ? 'debit' : 'credit',
                // السطر الأول الافتراضي (الحساب مخفي) يُعيَّن أول حساب
                // مستفيد تلقائياً — إصلاح 5.
                l.account ??
                    (_payees.isNotEmpty ? '${_payees.first['code']}' : ''),
                int.parse(l.amount),
              ),
        ],
      );
      if (mounted) Navigator.pop(context, true);
    } on StateError catch (e) {
      setState(() {
        _error = e.message;
        _busy = false;
      });
    } catch (e) {
      setState(() {
        _error = '$e';
        _busy = false;
      });
    }
  }
}

enum _PvSide { debit, credit }

class _PvLine {
  String? account;
  _PvSide side = _PvSide.debit;
  String amount = '';
}


enum _VoucherKind { cash, transfer }
