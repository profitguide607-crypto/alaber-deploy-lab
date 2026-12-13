import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/localization/app_strings.dart';

import 'native_identity_import_service.dart';
import 'native_permission_review_details.dart';
import 'native_identity_reconcile_details.dart';
import 'native_definition_reconcile_details.dart';

/// Two stages in the existing owner action: no preselected grants, a read-only
/// server preview, then a distinct explicit commit. Not a new screen or route.
class NativePermissionReconcileDialog extends StatefulWidget {
  const NativePermissionReconcileDialog({
    super.key,
    required this.importer,
    required this.review,
    this.identityOnly = false,
    this.definitionsOnly = false,
  });
  final NativeIdentityImporter importer;
  final NativeIdentityImportReview review;
  final bool identityOnly, definitionsOnly;
  @override
  State<NativePermissionReconcileDialog> createState() => _ReconcileState();
}

class _ReconcileState extends State<NativePermissionReconcileDialog> {
  final _selected = <int>{};
  NativePermissionReconcileReview? _preview;
  NativeIdentityReconcileReview? _identityPreview;
  NativeDefinitionReconcileReview? _definitionPreview;
  bool _definitionAccepted = false;
  bool _busy = false;
  bool _changedSource = false;
  Timer? _timer;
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
    super.dispose();
  }

  String? _message;
  String t(String ar, String en) =>
      Localizations.localeOf(context).languageCode == 'ar' ? ar : en;
  Future<void> _run(bool commit) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      if (commit) {
        if (widget.definitionsOnly) {
          await widget.importer.confirmDefinitionReconciliation(
            _definitionPreview!,
          );
        } else if (widget.identityOnly) {
          await widget.importer.confirmIdentityReconciliation(
            _identityPreview!,
          );
        } else {
          await widget.importer.confirmPermissionReconciliation(_preview!);
        }
        if (mounted) Navigator.pop(context, true);
      } else if (widget.definitionsOnly) {
        final value = await widget.importer.previewDefinitionReconciliation(
          widget.review,
        );
        if (mounted && widget.review.isCurrent) {
          setState(() {
            _definitionPreview = value;
            _definitionAccepted = false;
          });
        }
      } else if (widget.identityOnly) {
        final value = await widget.importer.previewIdentityReconciliation(
          widget.review,
          Set.of(_selected),
        );
        if (mounted && widget.review.isCurrent) {
          setState(() => _identityPreview = value);
        }
      } else {
        final value = await widget.importer.previewPermissionReconciliation(
          widget.review,
          Set.of(_selected),
          changedSource: _changedSource,
        );
        if (mounted && widget.review.isCurrent) {
          setState(() => _preview = value);
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _preview = null;
          _identityPreview = null;
          _definitionPreview = null;
          _definitionAccepted = false;
          _message = t(
            'لم تتأكد المصالحة. أعد التحقق من المالك وراجع الحالة مجدداً؛ لم يُرفع الحجر.',
            'Reconciliation is not confirmed. Verify the owner and review the current state again; quarantine remains.',
          );
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final valid = widget.review.isCurrent;
    return AlertDialog(
      title: Text(
        t(
          widget.definitionsOnly
              ? 'مصالحة تعريفات المصدر'
              : widget.identityOnly
              ? 'مصالحة بيانات الدخول والاتصال'
              : 'مصالحة الصلاحيات الأصلية المحددة',
          widget.definitionsOnly
              ? 'Reconcile source definitions'
              : widget.identityOnly
              ? 'Reconcile login and contact identity'
              : 'Reconcile selected original permissions',
        ),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!widget.identityOnly && !widget.definitionsOnly)
              Text(
                t(
                  'حدد الحسابات والشركات المقصودة فقط. تُعاين الحالة أولاً دون كتابة؛ الموافقة التالية تعيد الروابط الأصلية الناقصة فقط ولا تعدّل كلمة مرور أو دوراً خارجياً.',
                  'Select only the intended accounts and companies. Preview is read-only; the later approval restores missing original bindings only, without changing passwords or foreign roles.',
                ),
              ),
            if (!widget.identityOnly && !widget.definitionsOnly)
              CheckboxListTile(
                key: const Key('native-policy-mode'),
                value: _changedSource,
                onChanged: _busy || !valid
                    ? null
                    : (value) => setState(() {
                        _changedSource = value == true;
                        _preview = null;
                        widget.importer.discardReconciliationPreview();
                      }),
                title: Text(
                  t(
                    'تطبيق مجموعة الصلاحيات الحالية من المصدر بمراجعة الفروق',
                    'Apply current source permission set after reviewing differences',
                  ),
                ),
                subtitle: Text(
                  t(
                    'قد يضيف صلاحيات أو يسحبها للمجموعات المختارة فقط؛ لا تعديل للهوية أو كلمات المرور أو الأدوار الخارجية.',
                    'May add or withdraw permissions for selected sets only; identities, passwords and foreign roles are not changed.',
                  ),
                ),
              ),
            if (widget.definitionsOnly) ...[
              NativeDefinitionReconcileDetails(
                parent: widget.review,
                preview: _definitionPreview,
              ),
              if (_definitionPreview != null)
                CheckboxListTile(
                  key: const Key('native-definition-reconcile-accept'),
                  value: _definitionAccepted,
                  onChanged: !_busy && valid
                      ? (value) =>
                            setState(() => _definitionAccepted = value == true)
                      : null,
                  title: Text(
                    t(
                      'راجعت جميع الفروق المعروضة وأوافق على تطبيقها فقط',
                      'I reviewed all displayed differences and approve only these changes',
                    ),
                  ),
                ),
            ],
            if (widget.identityOnly)
              NativeIdentityReconcileDetails(
                review: widget.review,
                selected: _selected,
                preview: _identityPreview,
                onChanged: !_busy && valid
                    ? (index, selected) => setState(() {
                        selected
                            ? _selected.add(index)
                            : _selected.remove(index);
                        _identityPreview = null;
                        widget.importer.discardReconciliationPreview();
                      })
                    : null,
              ),
            if (!widget.identityOnly && !widget.definitionsOnly)
              NativePermissionReviewDetails(
                transfer: widget.review.permissions!,
                selected: _selected,
                missing: _preview?.missingIndices,
                onSelected: _busy || !valid
                    ? null
                    : (index, value) => setState(() {
                        if (value) {
                          _selected.add(index);
                        } else {
                          _selected.remove(index);
                        }
                        _preview = null;
                        widget.importer.discardReconciliationPreview();
                      }),
              ),
            if (_preview != null)
              Text(
                t(
                  _changedSource
                      ? 'مجموعات ستتغير: ${_preview!.restoredScopes}. راجع الإضافة والسحب أدناه.'
                      : 'روابط أصلية ناقصة ستُعاد: ${_preview!.restoredScopes}. أي تغير في الهدف يلغي الموافقة.',
                  _changedSource
                      ? 'Permission sets to change: ${_preview!.restoredScopes}. Review additions and withdrawals below.'
                      : 'Missing original bindings to restore: ${_preview!.restoredScopes}. Any target change invalidates approval.',
                ),
              ),
            if (_preview?.changedSource == true)
              for (final delta in _preview!.permissionDeltas)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    [
                      for (final scope
                          in widget.review.permissions!.scopes.where(
                            (s) =>
                                s.userId == delta['user_id'] &&
                                s.companyId == delta['company_id'],
                          ))
                        '${scope.userName} — ${Localizations.localeOf(context).languageCode == 'ar' ? scope.companyAr : scope.companyEn}',
                      for (final kind in [
                        'permissions_before',
                        'permissions_after',
                        'added',
                        'removed',
                      ])
                        '${switch (kind) {
                          'permissions_before' => t('قبل', 'Before'),
                          'permissions_after' => t('بعد', 'After'),
                          'added' => t('إضافة', 'Additions'),
                          _ => t('سحب', 'Withdrawals'),
                        }}: ${(delta[kind] as List).isEmpty ? t('لا شيء', 'None') : (delta[kind] as List).map((p) => context.strings.permissionLabel(p as String)).join('، ')}',
                    ].join('\n'),
                  ),
                ),
            if (!valid)
              Text(
                t(
                  'انتهت مراجعة المالك. أعد التحقق.',
                  'Owner review expired. Verify again.',
                ),
              ),
            if (_message != null)
              Semantics(liveRegion: true, child: Text(_message!)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(t('إلغاء', 'Cancel')),
        ),
        if (_preview == null &&
            _identityPreview == null &&
            _definitionPreview == null)
          FilledButton(
            key: const Key('native-reconcile-preview'),
            onPressed:
                !_busy &&
                    valid &&
                    (widget.definitionsOnly || _selected.isNotEmpty)
                ? () => _run(false)
                : null,
            child: Text(t('معاينة التغييرات فقط', 'Preview changes only')),
          ),
        if (_preview != null ||
            _identityPreview != null ||
            _definitionPreview != null)
          FilledButton(
            key: const Key('native-reconcile-confirm'),
            onPressed:
                !_busy &&
                    valid &&
                    (widget.definitionsOnly
                        ? _definitionAccepted &&
                              _definitionPreview!.isCurrent &&
                              _definitionPreview!.changedRecords > 0
                        : widget.identityOnly
                        ? _identityPreview!.isCurrent &&
                              _identityPreview!.changedUsers > 0
                        : _preview!.isCurrent && _preview!.restoredScopes > 0)
                ? () => _run(true)
                : null,
            child: Text(
              t(
                widget.definitionsOnly
                    ? 'أوافق على تحديث التعريفات المراجعة'
                    : widget.identityOnly
                    ? 'أوافق على تغييرات الهوية وإبطال الجلسات المعروضة'
                    : _changedSource
                    ? 'أوافق على فروق الصلاحيات المعروضة'
                    : 'أوافق على إعادة الروابط المحددة',
                widget.definitionsOnly
                    ? 'Approve reviewed definition updates'
                    : widget.identityOnly
                    ? 'Approve identity changes and displayed session revocations'
                    : _changedSource
                    ? 'Approve displayed permission changes'
                    : 'Approve selected binding restoration',
              ),
            ),
          ),
      ],
    );
  }
}
