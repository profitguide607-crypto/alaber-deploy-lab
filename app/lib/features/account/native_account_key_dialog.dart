import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import 'native_account_key_plan.dart';
import 'native_identity_import_service.dart';

/// A scoped dialog inside the existing owner import action, not a new screen,
/// authority, data store or endpoint. No account/key is preselected.
class NativeAccountKeyDialog extends ConsumerStatefulWidget {
  const NativeAccountKeyDialog({
    super.key,
    required this.importer,
    required this.review,
  });
  final NativeIdentityImporter importer;
  final NativeIdentityImportReview review;
  @override
  ConsumerState<NativeAccountKeyDialog> createState() =>
      _NativeAccountKeyState();
}

class _NativeAccountKeyState extends ConsumerState<NativeAccountKeyDialog> {
  final _selected = <String, String>{};
  NativeAccountKeyReview? _preview;
  bool _busy = false;
  String? _message;
  Timer? _timer;
  String t(String ar, String en) =>
      Localizations.localeOf(context).languageCode == 'ar' ? ar : en;
  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    widget.importer.discardReconciliationPreview();
    super.dispose();
  }

  Future<void> _run(bool commit) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      if (commit) {
        await widget.importer.confirmAccountKeys(_preview!);
        if (mounted) Navigator.pop(context, true);
      } else {
        final result = await widget.importer.previewAccountKeys(
          widget.review,
          Map.of(_selected),
        );
        if (mounted && widget.review.isCurrent) {
          setState(() => _preview = result);
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _preview = null;
          _message = t(
            'لم تتأكد النتيجة. أعد التحقق من المالك ومراجعة الحالة الحالية؛ لا تعِد إرسال إيصال قديم. بقي الحجر قائماً.',
            'Result unconfirmed. Verify the owner and review current state; do not replay an old receipt. Quarantine remains.',
          );
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(sessionProvider);
    ref.watch(localDatabaseProvider);
    ref.watch(networkSettingsProvider);
    ref.watch(selectedWarehouseProvider);
    final company = ref.watch(selectedCompanyProvider);
    final valid = widget.review.isCurrent;
    final accounts = widget.review.definitions!.manifest['accounts'] as List;
    final keys = nativeAccountKeyContracts.keys.toList()..sort();
    return AlertDialog(
      title: Text(t('مراجعة مفاتيح المحاسبة', 'Review accounting keys')),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(t('الشركة المحددة: $company', 'Selected company: $company')),
              Text(
                t(
                  'اختر الحساب والمفتاح صراحةً. الفحصان التقنيان والمعاينة لا يمثلان موافقة بشرية. يلزم تأكيد واحد منك بعد عرض الفروق. لا أرصدة أو معاملات أو صلاحيات جديدة، ولا رفع للحجر.',
                  'Explicitly select accounts and keys. Two technical checks and preview are not human consent. Your single confirmation follows the displayed deltas. No balances, transactions, new permissions or quarantine release.',
                ),
              ),
              if (!valid)
                Text(
                  t(
                    'انتهت المراجعة أو تغير السياق. أغلق وأعد التحقق.',
                    'Review expired or context changed. Close and verify again.',
                  ),
                ),
              if (_preview == null)
                for (final key in keys)
                  if (accounts.any(
                    (a) =>
                        nativeAccountKeyEligible(a as Map, company ?? '', key),
                  ))
                    DropdownButtonFormField<String>(
                      key: Key('native-account-key-$key'),
                      initialValue: _selected[key],
                      isExpanded: true,
                      decoration: InputDecoration(labelText: key),
                      hint: Text(
                        t('لا اختيار تلقائي', 'No automatic selection'),
                      ),
                      items: [
                        for (final a in accounts)
                          if (nativeAccountKeyEligible(
                            a as Map,
                            company ?? '',
                            key,
                          ))
                            DropdownMenuItem(
                              value: a['id'] as String,
                              child: Text(
                                '${a['code']} — ${a['nameAr']} / ${a['nameEn']}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                      ],
                      onChanged: !_busy && valid
                          ? (value) => setState(() {
                              if (value == null) {
                                _selected.remove(key);
                              } else {
                                _selected[key] = value;
                              }
                            })
                          : null,
                    ),
              if (_preview != null)
                for (final d in _preview!.deltas)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      '${d['company_id']}\n${d['code']} — ${d['name_ar']} / ${d['name_en']}\n${d['before'] ?? '∅'} → ${d['after']}',
                    ),
                  ),
              if (_message != null)
                Semantics(liveRegion: true, child: Text(_message!)),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: !_busy ? () => Navigator.pop(context, false) : null,
          child: Text(t('إلغاء', 'Cancel')),
        ),
        if (_preview != null)
          TextButton(
            onPressed: !_busy && valid
                ? () {
                    widget.importer.discardReconciliationPreview();
                    setState(() => _preview = null);
                  }
                : null,
            child: Text(t('تعديل الاختيار', 'Change selection')),
          ),
        FilledButton(
          key: Key(
            _preview == null
                ? 'native-account-keys-preview'
                : 'native-account-keys-confirm',
          ),
          onPressed:
              !_busy &&
                  valid &&
                  (_preview == null
                      ? _selected.isNotEmpty
                      : _preview!.isCurrent)
              ? () => _run(_preview != null)
              : null,
          child: Text(
            _preview == null
                ? t('فحص ومعاينة فقط', 'Check and preview only')
                : t(
                    'أوافق على ربط المفاتيح المعروضة',
                    'Approve displayed key bindings',
                  ),
          ),
        ),
      ],
    );
  }
}
