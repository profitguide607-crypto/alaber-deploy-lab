import '../../core/widgets/header_tools.dart';

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/routing/app_preferences.dart';
import '../../core/routing/unsaved_changes_guard.dart';
import '../../core/session/session_providers.dart';
import '../../core/database/local_database.dart';
import '../../core/widgets/save_feedback.dart';
import 'currency_settings_repository.dart';
import 'currency_catalog_repository.dart';
import 'currency_catalog_panel.dart';
import 'foreign_cash_panel.dart';
import 'package:app/core/widgets/status_snack.dart';

part 'currency_settings_editor_actions.dart';

class CurrencySettingsScreen extends ConsumerWidget {
  const CurrencySettingsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      _CurrencyEditor(key: ValueKey(ref.watch(selectedCompanyProvider)));
}

class _CurrencyEditor extends ConsumerStatefulWidget {
  const _CurrencyEditor({super.key});
  @override
  ConsumerState<_CurrencyEditor> createState() =>
      _CurrencySettingsScreenState();
}

class _CurrencySettingsScreenState extends ConsumerState<_CurrencyEditor> {
  String? _loadedCompany;
  String? _functionalCurrency;
  String? _savedBase;
  bool _loadingFields = false;
  final _guard = UnsavedChangesController();
  final _currencyFeedback = SaveFeedbackController();
  final _rateFeedback = <String, SaveFeedbackController>{};
  bool get _busy =>
      _currencyFeedback.busy || _rateFeedback.values.any((c) => c.busy);
  final _rateControllers = <String, TextEditingController>{};
  List<SupportedCurrency> _currencies = supportedCurrencies;

  void _ensureCurrencyFields(List<SupportedCurrency> currencies) {
    _currencies = currencies;
    for (final unit in currencies) {
      final code = unit.code;
      if (_rateControllers.containsKey(code)) continue;
      _rateControllers[code] = TextEditingController()
        ..addListener(() => _rateEdited(code));
      _rateFeedback[code] = SaveFeedbackController()..addListener(_syncDirty);
    }
  }

  @override
  void initState() {
    super.initState();
    for (final currency in supportedCurrencies) {
      final code = currency.code;
      _rateControllers[code] = TextEditingController()
        ..addListener(() => _rateEdited(code));
      _rateFeedback[code] = SaveFeedbackController()..addListener(_syncDirty);
    }
    _currencyFeedback.addListener(_syncDirty);
  }

  @override
  void dispose() {
    for (final controller in _rateControllers.values) {
      controller.dispose();
    }
    _currencyFeedback.removeListener(_syncDirty);
    _currencyFeedback.dispose();
    for (final feedback in _rateFeedback.values) {
      feedback.removeListener(_syncDirty);
      feedback.dispose();
    }
    _guard.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final companyId = ref.watch(selectedCompanyProvider);
    final rtl = Localizations.localeOf(context).languageCode == 'ar';
    if (companyId == null) {
      return const Scaffold(body: Center(child: Text('اختر الشركة أولاً')));
    }
    final catalog = ref.watch(currencyCatalogProvider);
    _ensureCurrencyFields(catalog.asData?.value ?? supportedCurrencies);
    final settings = ref.watch(currencySettingsProvider(companyId));
    settings.whenData((snapshot) => _loadSnapshot(companyId, snapshot));
    return UnsavedChangesScope(
      controller: _guard,
      child: Directionality(
        textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
        child: Scaffold(
          appBar: AppBar(
            actions: const [HeaderTools()],
            title: const Text('العملة الوظيفية وأسعار الصرف'),
          ),
          body: settings.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => _ErrorView(error: error),
            data: (snapshot) => _body(companyId, snapshot),
          ),
        ),
      ),
    );
  }

  Widget _body(String companyId, CurrencySettingsSnapshot snapshot) {
    final base = _functionalCurrency ?? snapshot.functionalCurrency;
    final foreign = base == null
        ? const <SupportedCurrency>[]
        : _currencies.where((item) => item.code != base);
    final updated = snapshot.updatedAt?.toLocal().toString() ?? 'غير متاح';
    return ListenableBuilder(
      listenable: Listenable.merge([
        _currencyFeedback,
        ..._rateFeedback.values,
      ]),
      builder: (context, _) => AbsorbPointer(
        absorbing: _busy,
        child: Form(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const CurrencyCatalogPanel(),
              ForeignCashPanel(key: ValueKey(companyId), company: companyId),
              if (snapshot.excludedRateScopes > 0)
                Text(
                  'استُبعدت ${snapshot.excludedRateScopes} معدلات بلا أساس عملة مطابق وموثق. السجلات الأصلية محفوظة للمراجعة؛ لا يُفترض سعر بديل.',
                ),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'العملة الوظيفية',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'المصدر: ${snapshot.source} · آخر تحديث: $updated · الحالة: ${_statusLabel(snapshot.status)}',
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'تُحفظ العملية محليًا أولًا ويمكن مزامنتها لاحقًا.',
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String>(
                        key: ValueKey('base:$companyId'),
                        isExpanded: true,
                        initialValue: base,
                        decoration: const InputDecoration(labelText: 'العملة'),
                        items: [
                          for (final currency in _currencies)
                            DropdownMenuItem(
                              value: currency.code,
                              child: Text(
                                '${currency.code} — ${currency.nameAr}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            setState(() => _functionalCurrency = value);
                            _currencyFeedback.edit(value);
                          }
                        },
                      ),
                      const SizedBox(height: 12),
                      SaveFeedbackButton(
                        controller: _currencyFeedback,
                        enabled: base != null && !_busy,
                        onSave: () => _saveCurrency(companyId, base!),
                        label: 'حفظ العملة الوظيفية',
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'أسعار الصرف اليدوية',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        base == null
                            ? 'اختر العملة الوظيفية أولًا لعرض أسعار الصرف.'
                            : 'الوحدة: 1 من العملة الأجنبية = قيمة من $base.',
                      ),
                      const SizedBox(height: 12),
                      if (base != _savedBase)
                        const Text(
                          'احفظ العملة الوظيفية أولًا؛ لا تُعتمد المعدلات على أساس غير محفوظ.',
                        ),
                      for (final currency in foreign)
                        _rateField(companyId, base, currency),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _rateField(
    String companyId,
    String? base,
    SupportedCurrency currency,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final field = TextFormField(
          controller: _rateControllers[currency.code],
          enabled: base == _savedBase && !_busy,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: '${currency.code} — ${currency.nameAr}',
            helperText: 'أرقام موجبة، حتى 6 منازل عشرية',
            helperMaxLines: 2,
          ),
          validator: (value) {
            try {
              CurrencyRateValue.fromDecimal(value ?? '');
              return null;
            } on FormatException catch (error) {
              return error.message;
            }
          },
        );
        final button = SaveFeedbackButton(
          controller: _rateFeedback[currency.code]!,
          enabled: !_busy && base != null && base == _savedBase,
          onSave: () => _saveRate(companyId, base!, currency.code),
          label: 'حفظ ${currency.code}',
        );
        if (constraints.maxWidth < 480 ||
            MediaQuery.textScalerOf(context).scale(16) > 20) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [field, const SizedBox(height: 8), button],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: field),
            const SizedBox(width: 8),
            Padding(padding: const EdgeInsets.only(top: 4), child: button),
          ],
        );
      },
    ),
  );

  void _message(String text) {
    showAutoSnack(context, text);
  }

  String _statusLabel(String status) => switch (status) {
    'current' => 'محدّث من السيرفر',
    'offline' => 'غير متصل؛ عرض محلي',
    'sync_disabled' => 'المزامنة معطلة',
    'local_only' => 'محلي فقط',
    _ => 'غير متاح',
  };
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.error});
  final Object error;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text('تعذر تحميل إعدادات العملة: $error'),
    ),
  );
}
