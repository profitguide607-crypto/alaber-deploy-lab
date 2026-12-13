import 'package:phone_numbers_parser/phone_numbers_parser.dart';

import '../../core/widgets/international_phone_field.dart';

import 'package:flutter/material.dart';

import '../../core/localization/app_strings.dart';
import '../../core/routing/unsaved_changes_guard.dart';
import '../cart/commerce_repository.dart';
import 'package:app/core/widgets/status_snack.dart';

/// Presentation only. The caller retains the existing scoped repository and
/// checks session, company and database identity before and after persistence.
class AccountAddressEditor extends StatefulWidget {
  const AccountAddressEditor({
    super.key,
    this.existing,
    required this.isCurrent,
    required this.onSave,
  });
  final CustomerAddress? existing;
  final bool Function() isCurrent;
  final Future<CustomerAddress> Function(Map<String, String> input) onSave;

  @override
  State<AccountAddressEditor> createState() => _AddressEditorState();
}

class _AddressEditorState extends State<AccountAddressEditor> {
  final _form = GlobalKey<FormState>();
  final _guard = UnsavedChangesController();
  late final Map<String, TextEditingController> _fields;
  bool _saving = false;
  bool _needsReview = false;
  bool _closing = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    final old = widget.existing;
    _fields = {
      'recipient': TextEditingController(text: old?.recipient ?? ''),
      'phone': TextEditingController(text: old?.phone ?? ''),
      'city': TextEditingController(text: old?.city ?? ''),
      'addressLine': TextEditingController(text: old?.addressLine ?? ''),
      // A country must be selected/entered, not invented for a new address.
      'countryCode': TextEditingController(text: old?.countryCode ?? ''),
    };
    for (final field in _fields.values) {
      field.addListener(_edited);
    }
  }

  IsoCode get _phoneCountry {
    final code = _fields['countryCode']!.text.trim().toUpperCase();
    return IsoCode.values.asNameMap()[code] ?? IsoCode.YE;
  }

  void _edited() {
    _guard.markDirty();
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final field in _fields.values) {
      field.removeListener(_edited);
      field.dispose();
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
        Navigator.of(context).pop(false);
      }
    } finally {
      _closing = false;
    }
  }

  Future<void> _save() async {
    if (_saving ||
        _needsReview ||
        _closing ||
        !_form.currentState!.validate()) {
      return;
    }
    if (!_current()) {
      setState(() {
        _needsReview = true;
        _message = _text(
          'تغيرت الجلسة أو الشركة؛ أعد فتح العنوان من سياقك الحالي.',
          'Session or company changed. Reopen from the current context.',
        );
      });
      return;
    }
    final input = {
      for (final field in _fields.entries) field.key: field.value.text.trim(),
    };
    input['phone'] = internationalPhone(
      input['phone']!,
      _phoneCountry,
      mobile: false,
    );
    setState(() {
      _saving = true;
      _message = null;
    });
    try {
      final saved = await widget.onSave(input);
      if (!mounted) return;
      if (!_current()) {
        setState(() {
          _saving = false;
          _needsReview = true;
          _message = _text(
            'تغير السياق بعد بدء الحفظ؛ راجع قائمة العناوين. لا تعِد الإرسال من هذه النافذة.',
            'Context changed after save began. Review addresses; do not resubmit here.',
          );
        });
        return;
      }
      _guard.markClean();
      showAutoSnack(context, saved.isPending
                ? _text(
                    'تم حفظ العنوان محليًا بانتظار المزامنة؛ ليس تأكيدًا من السيرفر.',
                    'Address saved locally, pending sync; not server confirmation.',
                  )
                : _text(
                    'تم حفظ العنوان محليًا على هذا الجهاز.',
                    'Address saved locally on this device.',
                  ),);
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        // A late repository/context failure can follow an actual local commit.
        // Never offer a fresh create ID merely because the result is uncertain.
        _needsReview = true;
        _message = _text(
          'لم يثبت اكتمال الحفظ. بقيت المدخلات؛ راجع قائمة العناوين والمزامنة قبل محاولة جديدة.',
          'Save completion is unverified. Input is retained; review addresses and sync before another attempt.',
        );
      });
    }
  }

  String _text(String ar, String en) => context.strings.isArabic ? ar : en;

  Widget _field(
    String key,
    String label,
    int min, {
    int? max,
    TextInputType? keyboard,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextFormField(
      key: ValueKey('address-$key'),
      controller: _fields[key],
      keyboardType: keyboard,
      maxLength: max,
      enabled: !_saving && !_needsReview,
      decoration: InputDecoration(labelText: label),
      validator: (value) => (value?.trim().length ?? 0) < min ? label : null,
    ),
  );

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
    canPop: !_saving && !_guard.isDirty,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && !_saving) _close();
    },
    child: AlertDialog(
      title: Text(
        widget.existing == null
            ? context.strings.addAddress
            : _text('تعديل العنوان', 'Edit address'),
      ),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_saving) const LinearProgressIndicator(),
                if (_message != null)
                  Semantics(liveRegion: true, child: Text(_message!)),
                _field('recipient', context.strings.recipient, 2),
                InternationalPhoneField(
                  controller: _fields['phone']!,
                  country: _phoneCountry,
                  onCountry: (value) =>
                      _fields['countryCode']!.text = value.name,
                  label: context.strings.phone,
                  mobile: false,
                  enabled: !_saving && !_needsReview,
                ),
                _field('city', context.strings.city, 2),
                _field('addressLine', context.strings.addressLine, 5),
                _field('countryCode', context.strings.countryCode, 2, max: 2),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : _close,
          child: Text(
            _needsReview
                ? _text('العودة للمراجعة', 'Return to review')
                : context.strings.cancel,
          ),
        ),
        FilledButton(
          onPressed: _saving || _needsReview ? null : _save,
          child: Text(
            _saving ? _text('جارٍ الحفظ…', 'Saving…') : context.strings.save,
          ),
        ),
      ],
    ),
  );
}
