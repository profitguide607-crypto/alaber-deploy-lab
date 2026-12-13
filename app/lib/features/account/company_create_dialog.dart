import 'package:flutter/material.dart';

import '../../core/routing/unsaved_changes_guard.dart';

/// Presentation only. The existing owner-protected repository remains the
/// authority; a draft never creates a company or grants a role by itself.
class CompanyCreateDialog extends StatefulWidget {
  const CompanyCreateDialog({
    super.key,
    required this.isCurrent,
    required this.onSave,
  });
  final bool Function() isCurrent;
  final Future<Map<String, dynamic>> Function(Map<String, String>) onSave;
  @override
  State<CompanyCreateDialog> createState() => _CompanyCreateDialogState();
}

class _CompanyCreateDialogState extends State<CompanyCreateDialog> {
  final _form = GlobalKey<FormState>();
  final _guard = UnsavedChangesController();
  final _ar = TextEditingController();
  final _en = TextEditingController();
  final _currency = TextEditingController();
  bool _saving = false, _review = false, _closing = false;
  String? _error;
  bool get _arabic => Localizations.localeOf(context).languageCode == 'ar';
  @override
  void initState() {
    super.initState();
    for (final controller in [_ar, _en, _currency]) {
      controller.addListener(_changed);
    }
  }

  void _changed() {
    _guard.markDirty();
    setState(() {});
  }

  @override
  void dispose() {
    for (final controller in [_ar, _en, _currency]) {
      controller.removeListener(_changed);
      controller.dispose();
    }
    _guard.dispose();
    super.dispose();
  }

  bool _current() {
    try {
      return mounted && widget.isCurrent();
    } catch (_) {
      return false;
    }
  }

  Future<void> _close() async {
    if (_saving || _closing) return;
    _closing = true;
    try {
      if (await _guard.confirmIfNeeded(context) && mounted && !_saving) {
        Navigator.of(context).pop();
      }
    } finally {
      _closing = false;
    }
  }

  Future<void> _save() async {
    if (_saving ||
        _review ||
        _closing ||
        _form.currentState?.validate() != true) {
      return;
    }
    if (!_current()) {
      setState(() {
        _review = true;
        _error = _arabic
            ? 'تغيرت الجلسة أو الشركة أو مساحة العمل؛ أعد فتح الشاشة.'
            : 'Session, company or workspace changed. Reopen the screen.';
      });
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final data = {
      'nameAr': _ar.text.trim(),
      'nameEn': _en.text.trim(),
      'currency': _currency.text.trim().toUpperCase(),
    };
    try {
      final company = await widget.onSave(data);
      if (!mounted) return;
      if (!_current() ||
          company['id'] is! String ||
          (company['id'] as String).isEmpty ||
          company['local_only'] != true ||
          company['name_ar'] != data['nameAr'] ||
          company['name_en'] != data['nameEn'] ||
          company['currency'] != data['currency']) {
        throw StateError('company_result_not_verified');
      }
      _guard.markClean();
      Navigator.of(context).pop(company);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _review = true;
          _error = _arabic
              ? 'لم يُعتمد اكتمال الحفظ. المدخلات محفوظة في النافذة؛ راجع قائمة الشركات قبل إعادة الإنشاء لتجنب التكرار.'
              : 'Save completion was not verified. Inputs remain here; review the company list before creating again to avoid duplicates.';
        });
      }
    }
  }

  String? _name(String? value) {
    final text = value?.trim() ?? '';
    return text.length < 2 ||
            text.length > 240 ||
            RegExp(r'[\x00-\x1F\x7F]').hasMatch(text)
        ? (_arabic ? 'أدخل اسمًا صحيحًا' : 'Enter a valid name')
        : null;
  }

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
    canPop: !_saving && !_guard.isDirty,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && !_saving) {
        _close();
      }
    },
    child: AlertDialog(
      title: Text(_arabic ? 'شركة جديدة على هذا الجهاز' : 'New local company'),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_saving) const LinearProgressIndicator(),
                if (_error != null)
                  Semantics(liveRegion: true, child: Text(_error!)),
                TextFormField(
                  key: const ValueKey('company-ar'),
                  controller: _ar,
                  enabled: !_saving && !_review,
                  decoration: InputDecoration(
                    labelText: _arabic
                        ? 'اسم الشركة بالعربية'
                        : 'Company name in Arabic',
                  ),
                  validator: _name,
                ),
                TextFormField(
                  key: const ValueKey('company-en'),
                  controller: _en,
                  enabled: !_saving && !_review,
                  decoration: InputDecoration(
                    labelText: _arabic
                        ? 'اسم الشركة بالإنجليزية'
                        : 'Company name in English',
                  ),
                  validator: _name,
                ),
                TextFormField(
                  key: const ValueKey('company-currency'),
                  controller: _currency,
                  enabled: !_saving && !_review,
                  maxLength: 3,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(
                    labelText: _arabic
                        ? 'رمز العملة الوظيفية'
                        : 'Functional currency code',
                    helperText: _arabic
                        ? 'أدخل الرمز صراحة؛ لا عملة مفترضة.'
                        : 'Enter explicitly; no assumed currency.',
                  ),
                  validator: (value) =>
                      RegExp(r'^[A-Za-z]{3}$').hasMatch(value?.trim() ?? '')
                      ? null
                      : (_arabic ? 'استخدم ثلاثة أحرف' : 'Use three letters'),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : _close,
          child: Text(
            _arabic
                ? (_review ? 'العودة للمراجعة' : 'إلغاء')
                : (_review ? 'Return to review' : 'Cancel'),
          ),
        ),
        FilledButton(
          onPressed: _saving || _review ? null : _save,
          child: Text(
            _arabic
                ? (_saving ? 'جارٍ الحفظ…' : 'حفظ محليًا')
                : (_saving ? 'Saving…' : 'Save locally'),
          ),
        ),
      ],
    ),
  );
}
