import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import 'native_identity_import_service.dart';

/// Inside the existing native owner-import action; no automatic approval,
/// policy defaults, separate screen, database, financial command or endpoint.
class NativeCompanyPolicyDialog extends ConsumerStatefulWidget {
  const NativeCompanyPolicyDialog({
    super.key,
    required this.importer,
    required this.review,
  });
  final NativeIdentityImporter importer;
  final NativeIdentityImportReview review;
  @override
  ConsumerState<NativeCompanyPolicyDialog> createState() =>
      _PolicyDialogState();
}

class _PolicyDialogState extends ConsumerState<NativeCompanyPolicyDialog> {
  NativeCompanyPolicyReview? _preview;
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

  String label(String field) => switch (field) {
    'fiscal_starts_on' => t('بداية السنة المالية', 'Fiscal year start'),
    'fiscal_ends_on' => t('نهاية السنة المالية', 'Fiscal year end'),
    'accounting_basis' => t('الأساس المحاسبي', 'Accounting basis'),
    'inventory_method' => t(
      'طريقة تقييم المخزون',
      'Inventory valuation method',
    ),
    'inventory_variance_account_id' => t(
      'حساب فروق المخزون',
      'Inventory variance account',
    ),
    'rounding_account_id' => t('حساب فروق التقريب', 'Rounding account'),
    'stock_adjustment_account_id' => t(
      'حساب تسويات الجرد',
      'Stock adjustment account',
    ),
    'cost_mapping_revision' => t(
      'مراجعة تعيينات التكلفة الأصلية',
      'Original cost-mapping revision',
    ),
    'source_revision' => t(
      'مراجعة السياسة في المصدر',
      'Original source policy revision',
    ),
    'cost_mappings_approved_by' => t(
      'المعتمد في المصدر، وليس اعتماداً جديداً',
      'Original approver, not a new approval',
    ),
    'cost_mappings_reason' => t(
      'سبب الاعتماد الأصلي',
      'Original approval reason',
    ),
    'cost_mappings_approved_at' => t(
      'وقت الاعتماد الأصلي',
      'Original approval time',
    ),
    'defaults_origin' => t(
      'أصل التهيئة الموثق',
      'Recorded initialization origin',
    ),
    _ => field,
  };
  String value(Object? raw) {
    if (raw == null) return t('غير معيّن', 'Not configured');
    if (raw == 'accrual') return t('الاستحقاق', 'Accrual');
    if (raw == 'weighted_average') {
      return t('المتوسط المرجح', 'Weighted average');
    }
    final accounts = widget.review.definitions!.manifest['accounts'] as List;
    for (final account in accounts) {
      if (account['id'] == raw) {
        return '${account['code']} — ${account['nameAr']} / ${account['nameEn']}';
      }
    }
    return '$raw';
  }

  Future<void> run(bool commit) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      if (commit) {
        await widget.importer.confirmCompanyPolicy(_preview!);
        if (mounted) Navigator.pop(context, true);
      } else {
        final preview = await widget.importer.previewCompanyPolicy(
          widget.review,
        );
        if (mounted && widget.review.isCurrent) {
          setState(() => _preview = preview);
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _preview = null;
          _message = t(
            'لم تتأكد النتيجة. راجع المصدر والمالك والحالة الحالية. لا إعادة تلقائية لموافقة قديمة، والحجر قائم.',
            'Result unconfirmed. Verify source, owner and current state. No automatic replay of old consent; quarantine remains.',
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
    ref.watch(selectedCompanyProvider);
    ref.watch(selectedWarehouseProvider);
    final valid =
        widget.review.isCurrent && (_preview == null || _preview!.isCurrent);
    return AlertDialog(
      title: Text(t('مراجعة سياسة الشركة', 'Review company policy')),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                t(
                  'تُنقل السنة المالية وتعيينات الحسابات واعتماداتها الأصلية كما هي، دون إنشاء أرصدة أو قيود أو تغيير صلاحيات. المراجعتان التقنيتان والمعاينة ليست موافقة بشرية. يلزم تأكيد واحد منك بعد قراءة الفروق.',
                  'Transfer the fiscal year, explicit account mappings and original approval evidence without balances, journal entries or permission changes. Technical checks and preview are not human consent. Your single confirmation follows the displayed deltas.',
                ),
              ),
              if (_preview != null) ...[
                Text(
                  t(
                    'مراجعة السيرفر الحالية: ${_preview!.targetRevision}؛ لا تستبدل بمراجعة المصدر.',
                    'Current server revision: ${_preview!.targetRevision}; it is not replaced by the source revision.',
                  ),
                ),
                if (!_preview!.mappingsConfigured)
                  Text(
                    t(
                      'التعيينات غير مكتملة؛ لن تُخترع حسابات بديلة أو تُعلن جاهزية التكلفة.',
                      'Mappings are incomplete; no accounts will be inferred and costing readiness is not asserted.',
                    ),
                  ),
                for (final delta in _preview!.deltas)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      '${label(delta['field'] as String)}\n${value(delta['before'])} → ${value(delta['after'])}',
                    ),
                  ),
              ],
              if (!valid)
                Text(
                  t(
                    'تغيّر المصدر أو النطاق أو انتهت المراجعة. أغلق وأعد التحقق.',
                    'Source/context changed or review expired. Close and verify again.',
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
        FilledButton(
          key: Key(
            _preview == null
                ? 'native-company-policy-preview'
                : 'native-company-policy-confirm',
          ),
          onPressed: !_busy && valid ? () => run(_preview != null) : null,
          child: Text(
            _preview == null
                ? t('فحص ومعاينة فقط', 'Check and preview only')
                : t(
                    'أوافق على فروق السياسة المعروضة',
                    'Approve displayed policy changes',
                  ),
          ),
        ),
      ],
    );
  }
}
