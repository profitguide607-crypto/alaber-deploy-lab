import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_entity_store.dart';
import '../../core/session/session_providers.dart';
import '../../core/widgets/document_nav_bar.dart';
import 'manual_document_revision.dart';

import 'package:app/core/widgets/status_snack.dart';

/// R163: وضع تعديل المستند المرحّل **داخل شاشته الأصلية** — أُلغيت ورقة
/// التعديل الموازية التي أضيفت في R162 (لا شاشات/نماذج مكررة). فلسفة
/// شاشة الكتالوج: تنقّل «سابق/تالي» برقم المستند بين الرمزين، والحفظ
/// بثلاث حالات: أحمر عند وجود تعديلات معلقة، أخضر بعد نجاح الحفظ
/// والترحيل، أبيض في السكون. أي فشل يُعرض بسبب مُفسَّر بالعربية ولا
/// يُدَّعى نجاح لم يحدث. الصلاحية: المدير الرئيسي (مالك مساحة العمل)
/// فقط — والتحقق الفعلي يعاد داخل معاملة المحرك (طبقة التفويض).
class InlineDocumentRevision extends ConsumerStatefulWidget {
  const InlineDocumentRevision({
    super.key,
    required this.store,
    required this.kind,
    required this.company,
    required this.rows,
    this.initialIndex = 0,
    required this.onChanged,
    this.onClose,
  });

  final LocalEntityStore store;

  /// payment_voucher | receipt_voucher | manual_journal | manual_sales_posting
  final String kind;
  final String company;
  final List<Map<String, dynamic>> rows;
  final int initialIndex;
  final VoidCallback onChanged;
  final VoidCallback? onClose;

  @override
  ConsumerState<InlineDocumentRevision> createState() =>
      _InlineDocumentRevisionState();
}

class _InlineDocumentRevisionState
    extends ConsumerState<InlineDocumentRevision> {
  int _index = 0;
  bool _busy = false;
  String? _rawError;

  /// فلسفة الكتالوج: أحمر = تعديلات معلقة، أخضر = حُفظ ورُحّل، أبيض = سكون.
  _SaveState _save = _SaveState.idle;

  final _amount = TextEditingController();
  final _party = TextEditingController();
  final _reference = TextEditingController();
  final _memo = TextEditingController();

  bool get _isJournal => widget.kind == 'manual_journal';

  Map<String, dynamic> get _row => widget.rows[_index];

  String get _docNumber =>
      '${_row['voucher_number'] ?? _row['invoice_number'] ?? _row['entry_number'] ?? _row['id']}';

  @override
  void initState() {
    super.initState();
    _index = widget.rows.isEmpty
        ? 0
        : widget.initialIndex.clamp(0, widget.rows.length - 1);
    _load();
  }

  @override
  void didUpdateWidget(covariant InlineDocumentRevision oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.rows.isEmpty) return;
    if (_index >= widget.rows.length) _index = widget.rows.length - 1;
  }

  @override
  void dispose() {
    _amount.dispose();
    _party.dispose();
    _reference.dispose();
    _memo.dispose();
    super.dispose();
  }

  /// فواتير المبيعات تُخزَّن بمفتاح company:invoice — يُعاد operationId
  /// الصحيح قبل الاستعلام (السندات والقيود تُخزَّن بمعرّف العملية كما هو).
  String _operationIdOf(Map<String, dynamic> row) {
    final id = '${row['id']}';
    if (widget.kind == 'manual_sales_posting' &&
        id.startsWith('${widget.company}:')) {
      return id.substring(widget.company.length + 1);
    }
    return id;
  }

  void _load() {
    if (widget.rows.isEmpty) return;
    final row = _row;
    _amount.text = '${(row['amount_minor'] as num?)?.toInt() ?? 0}';
    _party.text = '${row['payee_name'] ?? row['payer_name'] ?? ''}';
    _reference.text = '${row['reference'] ?? ''}';
    _memo.text = '${row['memo'] ?? ''}';
    _save = _SaveState.idle;
    _rawError = null;
  }

  bool get _dirty {
    final row = _row;
    if (_isJournal) return _memo.text.trim() != '${row['memo'] ?? ''}'.trim();
    return _amount.text.trim() !=
            '${(row['amount_minor'] as num?)?.toInt() ?? 0}' ||
        _party.text.trim() !=
            '${row['payee_name'] ?? row['payer_name'] ?? ''}'.trim() ||
        _reference.text.trim() != '${row['reference'] ?? ''}'.trim();
  }

  String _errorText(String raw) => switch (raw) {
    'sales_invoice_has_later_stock_moves' =>
      'لا يمكن التعديل الآن: توجد حركات مخزنية لاحقة على أصناف هذه الفاتورة '
          '(مردود أو صرف لاحق). عدّل الفاتورة يجعل المطابقة المحاسبية '
          'والمخزنية غير صحيحة — عالج تعارض حركة الصنف أولًا بطريقة سليمة '
          'ثم أعد التعديل.',
    'document_edit_permission_denied' =>
      'التعديل متاح للمدير الرئيسي (مالك مساحة العمل) فقط.',
    'document_already_revised' =>
      'هذا المستند مُعدَّل سابقًا؛ لا تُقبل سلسلة تعديل مزدوجة.',
    'document_not_found' => 'المستند غير موجود في السجل المحلي.',
    'document_not_posted' => 'لا يُعدَّل إلا مستند مرحّل.',
    _ => 'تعذر الحفظ: $raw',
  };

  /// إصلاح 9 (تحقق): الحفظ يرحّل فوراً فلا توجد حالة مسودة للسندات —
  /// التعديل يتم بإلغاء الترحيل (قيد عكسي) وإعادة الحفظ والترحيل من
  /// الشاشة نفسها عبر المحرك، وفقط فواتير المبيعات بحركات مخزنية لاحقة
  /// تُرفض. لذلك لا حاجة لمسار حفظ مسودة منفصل.
  Future<void> _saveNow() async {
    if (_busy || widget.rows.isEmpty) return;
    final user = ref.read(sessionProvider).asData?.value;
    if (user == null) {
      setState(() => _rawError = 'document_edit_permission_denied');
      return;
    }
    setState(() {
      _busy = true;
      _rawError = null;
      _save = _SaveState.pending;
    });
    try {
      final row = _row;
      final operationId = _operationIdOf(row);
      final amount =
          int.tryParse(_amount.text.trim()) ??
          (row['amount_minor'] as num?)?.toInt() ??
          0;
      final Map<String, dynamic> edited;
      if (widget.kind == 'payment_voucher') {
        edited = {
          'amount_minor': amount,
          'currency': row['currency'],
          'payee_name': _party.text.trim(),
          'reference': _reference.text.trim(),
          'source_role': row['source_role'],
          'counterparty_account': row['counterparty_account'],
          'lines': [
            {
              'side': 'debit',
              'account': '${row['counterparty_account'] ?? ''}',
              'amount_minor': amount,
            },
          ],
        };
      } else if (widget.kind == 'receipt_voucher') {
        edited = {
          'amount_minor': amount,
          'currency': row['currency'],
          'payer_name': _party.text.trim(),
          'reference': _reference.text.trim(),
          'destination_role': row['destination_role'],
          'counterparty_account': row['counterparty_account'],
          'lines': [
            {
              'side': 'credit',
              'account': '${row['counterparty_account'] ?? ''}',
              'amount_minor': amount,
            },
          ],
        };
      } else if (widget.kind == 'manual_sales_posting') {
        // فواتير المبيعات: تُعدَّل أسطرها عبر محرك الترحيل بعد رفع أي حركة
        // مخزنية لاحقة — الحقول المسموحة هنا هي ما يسمح به عقد manual_sales_v1.
        edited = {
          'currency': row['currency'],
          'warehouse_id': row['warehouse_id'],
          'rate_micro': row['rate_micro'],
          'lines': (row['lines'] as List? ?? []).whereType<Map>().toList(),
        };
      } else {
        // القيد اليدوي: المبالغ المرحّلة غير قابلة للكتابة (عقد محمي)،
        // والتعديل الآمن المتاح: البيان — بإلغاء وإعادة ترحيل بنفس الأسطر.
        edited = {
          'currency': row['currency'],
          'memo': _memo.text.trim(),
          'lines': (row['lines'] as List? ?? []).whereType<Map>().toList(),
        };
      }
      final result = ManualDocumentRevisionService(widget.store).revise(
        kind: widget.kind,
        company: widget.company,
        operationId: operationId,
        edited: edited,
        actorId: user.id,
        actorName: user.displayName ?? user.id,
        isWorkspaceOwner: user.isWorkspaceOwner,
        hasCompaniesManage: false,
      );
      if (!mounted) return;
      // أعد تحميل الصف بعد الترحيل: السجل القديم حُذف منطقيًا.
      final fresh = ManualDocumentRevisionService(widget.store)
          .latestRow(widget.kind, widget.company, operationId);
      if (fresh != null && widget.rows.isNotEmpty) {
        widget.rows[_index] = fresh;
      }
      setState(() {
        _save = _SaveState.saved;
        _load();
      });
      widget.onChanged();
      if (mounted) {
        showAutoSnack(
          context,
          'حُفظ ورُحّل ${result['voucher_number'] ?? result['invoice_id'] ?? result['entry_id'] ?? _docNumber}',
        );
      }
    } on StateError catch (e) {
      if (!mounted) return;
      setState(() {
        _save = _SaveState.idle;
        _rawError = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _save = _SaveState.idle;
        _rawError = '$e';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(sessionProvider).asData?.value;
    // بوابة العرض فقط — التحقق الفعلي يتم داخل معاملة المحرك (طبقة التفويض).
    final canEdit = ManualDocumentRevisionService(widget.store).canEdit(
      isWorkspaceOwner: user?.isWorkspaceOwner ?? false,
      hasCompaniesManage: false,
    );
    if (!canEdit) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Text('التعديل متاح للمدير الرئيسي (مالك مساحة العمل) فقط.'),
      );
    }
    if (widget.rows.isEmpty) return const SizedBox.shrink();
    final savedColor = _save == _SaveState.pending
        ? Colors.red.shade700
        : _save == _SaveState.saved
        ? const Color(0xFF166534)
        : null;
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                // مُوحَّد مع شاشة المستودع: نفس مكوّن التنقّل (فلسفة الكتالوج)
                // مع أرقام المستندات بين الرمزين — لا مكوّن مكرر.
                child: DocumentNavBar(
                  index: _index,
                  count: widget.rows.length,
                  label: _docNumber,
                  previousTooltip: 'المستند السابق',
                  nextTooltip: 'المستند التالي',
                  onMoved: (i) {
                    if (_busy) return;
                    setState(() {
                      _index = i;
                      _load();
                    });
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_isJournal)
            TextField(
              controller: _memo,
              enabled: !_busy,
              decoration: const InputDecoration(labelText: 'بيان القيد'),
              onChanged: (_) => setState(() {}),
            )
          else ...[
            TextField(
              controller: _amount,
              enabled: !_busy,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'المبلغ (${_row['currency'] ?? ''})',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _party,
              enabled: !_busy,
              decoration: InputDecoration(
                labelText: widget.kind == 'payment_voucher'
                    ? 'المستفيد'
                    : 'الدافع',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _reference,
              enabled: !_busy,
              decoration: const InputDecoration(labelText: 'المرجع'),
              onChanged: (_) => setState(() {}),
            ),
          ],
          if (_rawError != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _errorText(_rawError!),
                key: const Key('revision-error'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              if (widget.onClose != null)
                TextButton(
                  onPressed: _busy ? null : widget.onClose,
                  child: const Text('إنهاء التعديل'),
                ),
              const Spacer(),
              FilledButton(
                key: const Key('revision-save'),
                style: FilledButton.styleFrom(
                  backgroundColor: savedColor,
                  foregroundColor: savedColor == null ? null : Colors.white,
                ),
                onPressed: _busy || !_dirty ? null : _saveNow,
                child: Text(
                  _save == _SaveState.pending
                      ? 'جارٍ الحفظ…'
                      : _save == _SaveState.saved
                      ? 'حُفظ ورُحّل ✓'
                      : 'حفظ وإعادة الترحيل',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

enum _SaveState { idle, pending, saved }
