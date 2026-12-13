part of 'currency_settings_screen.dart';

// ignore_for_file: invalid_use_of_protected_member
extension _CurrencyEditorActions on _CurrencySettingsScreenState {
  String _rateSnapshot(String code) =>
      jsonEncode([_savedBase, _rateControllers[code]!.text]);

  void _rateEdited(String code) {
    if (!_loadingFields) _rateFeedback[code]!.edit(_rateSnapshot(code));
  }

  void _syncDirty() {
    if (_currencyFeedback.dirty || _rateFeedback.values.any((c) => c.dirty)) {
      _guard.markDirty();
    } else {
      _guard.markClean();
    }
  }

  void _loadSnapshot(String company, CurrencySettingsSnapshot snapshot) {
    if (_loadedCompany == company) return;
    // Remount this state on company changes: the selected company is not a
    // license to carry exchange rates or an acknowledgement from another one.
    _loadedCompany = company;
    _loadingFields = true;
    _savedBase = _functionalCurrency = snapshot.functionalCurrency;
    _currencyFeedback.load(_functionalCurrency ?? '', notify: false);
    for (final currency in _currencies) {
      final code = currency.code;
      final latest = snapshot.latestRate(code);
      _rateControllers[code]!.text = code == _savedBase
          ? ''
          : latest?.rate.display ?? '';
      _rateFeedback[code]!.load(_rateSnapshot(code), notify: false);
    }
    _loadingFields = false;
    _guard.markClean();
  }

  bool _sameContext(String company, Object? actor, Object? database) =>
      mounted &&
      _loadedCompany == company &&
      ref.read(selectedCompanyProvider) == company &&
      identical(actor, ref.read(sessionProvider).asData?.value) &&
      identical(database, ref.read(localDatabaseProvider).asData?.value);

  Future<void> _saveCurrency(String company, String currency) async {
    if (_busy || !_currencyFeedback.canSave) return;
    if (_rateFeedback.values.any((c) => c.dirty)) {
      _message(
        'احفظ أو راجع تعديلات المعدلات أولًا قبل تغيير العملة الوظيفية.',
      );
      return;
    }
    final actor = ref.read(sessionProvider).asData?.value;
    final db = ref.read(localDatabaseProvider).asData?.value;
    if (!_currencyFeedback.begin()) return;
    try {
      final result = await ref
          .read(currencySettingsRepositoryProvider)
          .setFunctionalCurrency(company, currency);
      if (!_sameContext(company, actor, db)) {
        _currencyFeedback.fail();
        return;
      }
      _savedBase = currency;
      _currencyFeedback.succeed();
      // Do not reuse a rate quoted against the previous functional currency.
      _loadingFields = true;
      for (final code in _rateControllers.keys) {
        _rateControllers[code]!.clear();
        _rateFeedback[code]!.load(_rateSnapshot(code));
      }
      _loadingFields = false;
      ref.invalidate(currencySettingsProvider(company));
      _message(
        result['local_only'] == true
            ? 'تم الحفظ محليًا فقط (الشركة local_only).'
            : result['sync_disabled'] == true
            ? 'تم الحفظ محليًا؛ المزامنة معطلة.'
            : result['local_pending'] == true
            ? 'تم الحفظ محليًا بانتظار المزامنة.'
            : 'تم تأكيد العملة من السيرفر.',
      );
      setState(() {});
    } catch (_) {
      _currencyFeedback.fail();
      if (_sameContext(company, actor, db)) {
        _message(
          'تعذر اعتماد العملة. راجع الصلاحيات والفترة وسجل النشاط؛ بقيت المدخلات للمراجعة.',
        );
      }
    }
  }

  Future<void> _saveRate(String company, String base, String currency) async {
    final feedback = _rateFeedback[currency]!;
    if (_busy ||
        base != _savedBase ||
        _currencyFeedback.dirty ||
        !feedback.canSave) {
      return;
    }
    final text = _rateControllers[currency]!.text;
    try {
      CurrencyRateValue.fromDecimal(text);
    } on FormatException {
      _message('أدخل معدلًا موجبًا صحيحًا حتى 6 منازل عشرية.');
      return;
    }
    final actor = ref.read(sessionProvider).asData?.value;
    final db = ref.read(localDatabaseProvider).asData?.value;
    if (!feedback.begin()) return;
    try {
      final saved = await ref
          .read(currencySettingsRepositoryProvider)
          .setRate(
            companyId: company,
            functionalCurrency: base,
            currency: currency,
            rate: text,
          );
      if (!_sameContext(company, actor, db)) {
        feedback.fail();
        return;
      }
      final local =
          ref.read(currencySettingsProvider(company)).asData?.value.status ==
          'local_only';
      feedback.succeed();
      ref.invalidate(currencySettingsProvider(company));
      _message(
        saved.pending
            ? 'تم حفظ المعدل محليًا بانتظار المزامنة أو تفعيلها.'
            : local || actor?.isLocalOnly == true
            ? 'تم اعتماد المعدل محليًا لهذه الشركة؛ ليس تأكيدًا من السيرفر.'
            : 'تم تأكيد المعدل من السيرفر.',
      );
    } catch (_) {
      feedback.fail();
      if (_sameContext(company, actor, db)) {
        _message(
          'تعذر اعتماد المعدل. راجع السياق والصلاحيات والسعر؛ لا تُعتبر العملية مؤكدة.',
        );
      }
    }
  }
}
