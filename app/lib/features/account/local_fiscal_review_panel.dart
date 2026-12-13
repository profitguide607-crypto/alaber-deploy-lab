import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../accounting/local_fiscal_review.dart';
import '../accounting/local_fiscal_close.dart';
import '../auth/auth_repository.dart';

/// Reuses the company profile; does not introduce a parallel fiscal ledger.
class LocalFiscalReviewPanel extends ConsumerStatefulWidget {
  const LocalFiscalReviewPanel({super.key, required this.company});
  final String company;
  @override
  ConsumerState<LocalFiscalReviewPanel> createState() => _FiscalReviewState();
}

class _FiscalReviewState extends ConsumerState<LocalFiscalReviewPanel> {
  int _year = DateTime.now().toUtc().year;
  int _generation = 0;
  bool _busy = false;
  Map<String, dynamic>? _review;
  String? _error;
  String? _retained;

  @override
  void didUpdateWidget(covariant LocalFiscalReviewPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.company != widget.company) {
      _generation++;
      _review = null;
      _retained = null;
      _error = null;
      _busy = false;
    }
  }

  Future<void> _read() async {
    if (_busy) return;
    final generation = ++_generation, company = widget.company, year = _year;
    final actor = ref.read(sessionProvider).asData?.value;
    setState(() {
      _busy = true;
      _error = null;
      _review = null;
      _retained = null;
    });
    try {
      final db = await ref.read(localDatabaseProvider.future);
      if (!mounted ||
          generation != _generation ||
          company != widget.company ||
          ref.read(selectedCompanyProvider) != company ||
          !identical(actor, ref.read(sessionProvider).asData?.value) ||
          !identical(db, ref.read(localDatabaseProvider).asData?.value)) {
        return;
      }
      final store = LocalEntityStore(db);
      final current = actor == null
          ? null
          : store.get('session_user', actor.id);
      final user = current == null ? actor : SessionUser.fromJson(current);
      if (user == null ||
          !user.isActive ||
          user.isGuest ||
          !user.isLocalOnly ||
          !user.hasPermissionFor(company, 'reports:read')) {
        throw StateError('permission_denied');
      }
      final result = LocalFiscalReview(store).review(company, year);
      if (mounted && generation == _generation) {
        setState(() => _review = result);
      }
    } catch (e) {
      if (mounted && generation == _generation) setState(() => _error = '$e');
    } finally {
      if (mounted && generation == _generation) setState(() => _busy = false);
    }
  }

  Future<void> _close() async {
    final reviewed = _review;
    if (_busy || reviewed == null || _retained == null) return;
    final actor = ref.read(sessionProvider).asData?.value;
    final company = widget.company, year = _year, retained = _retained!;
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('تأكيد إقفال السنة وافتتاح التالية'),
        content: const Text(
          'ستُرحّل نتيجة السنة وتُقفل فترتها ويُحفظ مستند افتتاح دون تكرار الأرصدة في الدفتر. لا تتجاوز هذه العملية موانع المراجعة.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('إقفال وافتتاح'),
          ),
        ],
      ),
    );
    if (yes != true ||
        !mounted ||
        company != widget.company ||
        year != _year ||
        reviewed != _review ||
        !identical(actor, ref.read(sessionProvider).asData?.value)) {
      return;
    }
    setState(() => _busy = true);
    try {
      await ref
          .read(localFiscalCloseProvider)
          .close(
            company: company,
            year: year,
            retainedAccountId: retained,
            reviewedSource: '${reviewed['source_fingerprint']}',
            reviewedConfiguration: '${reviewed['configuration_fingerprint']}',
          );
      if (mounted && company == widget.company && year == _year) {
        setState(() {});
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = 'تعذر الإقفال؛ راجع موانع الفترة والحسابات: $e',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final actor = ref.watch(sessionProvider).asData?.value;
    if (actor?.isLocalOnly != true ||
        actor?.isGuest == true ||
        actor?.hasPermissionFor(widget.company, 'reports:read') != true) {
      return const SizedBox.shrink();
    }
    final result = _review;
    final db = ref.watch(localDatabaseProvider).asData?.value;
    final equities = db == null
        ? <Map<String, dynamic>>[]
        : LocalEntityStore(db)
              .list('ledger_account')
              .where(
                (r) =>
                    r['_company'] == widget.company &&
                    r['account_type'] == 'equity' &&
                    [true, 1].contains(r['is_active']) &&
                    [true, 1].contains(r['is_posting']),
              )
              .toList();
    final canClose =
        result != null &&
        ref.read(localFiscalCloseProvider).allowed(widget.company) &&
        (result['blockers'] as List).every(
          (b) => b == 'annual_close_open_rollforward_not_UI_accepted',
        );
    return Card(
      child: ExpansionTile(
        title: const Text('السنة المالية — المراجعة والإقفال المحلي'),
        subtitle: const Text('الإقفال والافتتاح وانتقال الفروق غير معتمدة بعد'),
        childrenPadding: const EdgeInsets.all(16),
        children: [
          const Text(
            'لا تنشئ هذه المراجعة قيوداً افتتاحية أو ختامية، ولا تفك قفل '
            'الفترات. الأرصدة الافتتاحية هنا تجميع للقيود السابقة وليست مستنداً جديداً.',
          ),
          DropdownButtonFormField<int>(
            initialValue: _year,
            decoration: const InputDecoration(labelText: 'سنة بداية الفترة'),
            items: [
              for (var y = DateTime.now().toUtc().year; y >= 1900; y--)
                DropdownMenuItem(value: y, child: Text('$y')),
            ],
            onChanged: _busy
                ? null
                : (value) {
                    if (value != null) {
                      setState(() {
                        _year = value;
                        _generation++;
                        _review = null;
                                          _retained = null;
                                          _error = null;
                      });
                    }
                  },
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: _busy ? null : _read,
            child: Text(_busy ? 'جارٍ التحقق...' : 'قراءة أدلة السنة المالية'),
          ),
          if (_error != null) SelectableText('تعذر إكمال المراجعة: $_error'),
          if (result != null) ...[
            SelectableText(
              'الفترة: ${result['starts_on']} — ${result['ends_on']}\n'
              'بداية التالية: ${result['next_starts_on']}\n'
              'عدد القيود المصدرية حتى نهاية الفترة: ${result['source_journal_count']}\n'
              'نتيجة الفترة بوحدات العملة الصغرى: ${result['period_net_income_minor']} '
              '${result['currency']}\n'
              'بصمة القيود: ${result['source_fingerprint']}',
            ),
            DropdownButtonFormField<String>(
              key: ValueKey((widget.company, _retained)),
              initialValue: equities.any((r) => r['id'] == _retained)
                  ? _retained
                  : null,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'حساب الأرباح المحتجزة المعتمد',
              ),
              items: [
                for (final r in equities)
                  DropdownMenuItem(
                    value: '${r['id']}',
                    child: Text('${r['code']} · ${r['name_ar']}'),
                  ),
              ],
              onChanged: _busy ? null : (v) => setState(() => _retained = v),
            ),
            FilledButton(
              onPressed: canClose && !_busy && _retained != null
                  ? _close
                  : null,
              child: const Text('إقفال السنة وافتتاح التالية'),
            ),
            for (final row in (result['balances'] as List).cast<Map>())
              SelectableText(
                '${row['account']}: '
                '${row['opening_debit_minus_credit_minor']} + '
                '${row['movement_debit_minus_credit_minor']} = '
                '${row['closing_debit_minus_credit_minor']}',
              ),
          ],
        ],
      ),
    );
  }
}
