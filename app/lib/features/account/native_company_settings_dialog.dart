import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import 'native_identity_import_service.dart';

class NativeCompanySettingsDialog extends ConsumerStatefulWidget {
  const NativeCompanySettingsDialog({
    super.key,
    required this.importer,
    required this.review,
    required this.kind,
  });
  final NativeIdentityImporter importer;
  final NativeIdentityImportReview review;
  final String kind;
  @override
  ConsumerState<NativeCompanySettingsDialog> createState() =>
      _SettingsDialogState();
}

class _SettingsDialogState extends ConsumerState<NativeCompanySettingsDialog> {
  NativeCompanySettingsReview? _preview;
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

  Future<void> run(bool commit) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      if (commit) {
        await widget.importer.confirmCompanySettings(_preview!);
        if (mounted) Navigator.pop(context, true);
      } else {
        final result = await widget.importer.previewCompanySettings(
          widget.review,
          widget.kind,
        );
        if (mounted) setState(() => _preview = result);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _preview = null;
          _message = t(
            'لم تتأكد النتيجة. راجع المصدر والمالك والحالة الحالية؛ لا إعادة تلقائية لموافقة قديمة. الحجر قائم.',
            'Result unconfirmed. Review source, owner and current state; no automatic replay of old consent. Quarantine remains.',
          );
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String display(dynamic value) => value == null
      ? t('غير معيّن', 'Not configured')
      : value is Map || value is List
      ? const JsonEncoder.withIndent('  ').convert(value)
      : '$value';
  @override
  Widget build(BuildContext context) {
    ref.watch(sessionProvider);
    ref.watch(localDatabaseProvider);
    ref.watch(networkSettingsProvider);
    ref.watch(selectedCompanyProvider);
    ref.watch(selectedWarehouseProvider);
    final valid =
            widget.review.isCurrent &&
            (_preview == null || _preview!.isCurrent),
        profile = widget.kind == 'profile';
    return AlertDialog(
      title: Text(
        profile
            ? t('مراجعة ملف الشركة', 'Review company profile')
            : t(
                'مراجعة التاريخ الضريبي الأصلي',
                'Review original tax policy history',
              ),
      ),
      content: SizedBox(
        width: 540,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                profile
                    ? t(
                        'تُراجع أسماء الشركة والعنوان والمدينة والدولة كما في المصدر. لا تغيير لاسم التطبيق أو بيانات المالك. مراجع الصور محفوظة فقط؛ نقل الملفات وقبولها في البند الثالث.',
                        'Review original company names, address, city and country. App branding and owner data are unchanged. Image references are preserved only; transfer and acceptance belong to item 3.',
                      )
                    : t(
                        'تُنقل المعرفات والإصدارات وتواريخ السريان وحالات المسودة/الاعتماد وأدلتها الأصلية. لا إنشاء اعتماد ضريبي جديد أو تاريخ بديل، ولا معاملات مالية.',
                        'Transfer original IDs, revisions, effective dates, draft/approved states and original evidence. No new tax approval, substitute dates or financial transactions.',
                      ),
              ),
              Text(
                t(
                  'الفحصان التقنيان والمعاينة لا يمثلان موافقة بشرية. يلزم تأكيد واحد منك على الفروق المعروضة.',
                  'Technical checks and preview are not human consent. One explicit confirmation follows the displayed changes.',
                ),
              ),
              if (_preview != null) ...[
                if (_preview!.mediaDeferred)
                  Text(
                    t(
                      'مرجع الصورة مختلف: محفوظ للمراجعة اللاحقة، ولم يُنشر أو يُستبدل في السيرفر.',
                      'Image reference differs: preserved for later review, not published or replaced on the server.',
                    ),
                  ),
                for (final delta in _preview!.deltas)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      '${delta['kind']} — ${delta['field']}\n${display(delta['before'])}\n→ ${display(delta['after'])}',
                    ),
                  ),
                if (!profile)
                  ExpansionTile(
                    title: Text(
                      t(
                        'أدلة الاعتماد الضريبي الأصلية',
                        'Original tax approval evidence',
                      ),
                    ),
                    children: [
                      SelectableText(
                        display(_preview!.snapshot.source['audits']),
                      ),
                    ],
                  ),
              ],
              if (!valid)
                Text(
                  t(
                    'انتهت المراجعة أو تغير المصدر أو النطاق. أغلق وأعد التحقق.',
                    'Review expired or source/context changed. Close and verify again.',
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
                ? 'native-company-settings-preview'
                : 'native-company-settings-confirm',
          ),
          onPressed: !_busy && valid ? () => run(_preview != null) : null,
          child: Text(
            _preview == null
                ? t('فحص ومعاينة فقط', 'Check and preview only')
                : t('أوافق على الفروق المعروضة', 'Approve displayed changes'),
          ),
        ),
      ],
    );
  }
}
