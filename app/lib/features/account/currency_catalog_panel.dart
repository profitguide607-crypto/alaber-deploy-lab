import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import 'currency_catalog_repository.dart';
import 'currency_settings_models.dart';
import 'package:app/core/widgets/status_snack.dart';

class CurrencyCatalogPanel extends ConsumerWidget {
  const CurrencyCatalogPanel({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(sessionProvider);
    final catalog = ref.watch(currencyCatalogProvider);
    final canManage = ref.read(currencyCatalogRepositoryProvider).canManage;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'دليل العملات',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const Text(
              'إضافة تعريف عملة لا تنشئ رصيدًا أو سعر صرف. الرمز والدقة ثابتان بعد التسجيل؛ تعديل الأسماء فقط.',
            ),
            if (canManage)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text('إضافة عملة جديدة'),
                  onPressed: () => _open(context, ref),
                ),
              ),
            catalog.when(
              loading: () => const LinearProgressIndicator(),
              error: (_, _) => TextButton(
                onPressed: () => ref.invalidate(currencyCatalogProvider),
                child: const Text('تعذر تحميل دليل العملات — إعادة المحاولة'),
              ),
              data: (units) => Column(
                children: [
                  for (final unit in units)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('${unit.code} — ${unit.nameAr}'),
                      subtitle: Text(
                        '${unit.nameEn} · المنازل العشرية: ${unit.minorUnit}',
                      ),
                      trailing:
                          canManage &&
                              ref
                                  .read(currencyCatalogRepositoryProvider)
                                  .isRegistered(unit.code)
                          ? IconButton(
                              tooltip: 'تعديل أسماء ${unit.code}',
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: () => _open(context, ref, unit),
                            )
                          : null,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _open(
    BuildContext context,
    WidgetRef ref, [
    SupportedCurrency? currency,
  ]) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CurrencyDefinitionDialog(currency: currency),
    );
    if (!context.mounted || saved != true) return;
    final local = ref.read(sessionProvider).asData?.value?.isLocalOnly == true;
    showAutoSnack(
          context,
          local
              ? 'تم حفظ تعريف العملة محليًا؛ لم يُنشأ رصيد أو سعر صرف.'
              : 'تم تأكيد تعريف العملة من السيرفر.',
        );
  }
}

class _CurrencyDefinitionDialog extends ConsumerStatefulWidget {
  const _CurrencyDefinitionDialog({this.currency});
  final SupportedCurrency? currency;
  @override
  ConsumerState<_CurrencyDefinitionDialog> createState() =>
      _CurrencyDefinitionDialogState();
}

class _CurrencyDefinitionDialogState
    extends ConsumerState<_CurrencyDefinitionDialog> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _code, _ar, _en;
  late int _digits;
  bool _saving = false;
  String? _error;
  late final Object? _actor;
  late final String? _company;
  @override
  void initState() {
    super.initState();
    _code = TextEditingController(text: widget.currency?.code ?? '');
    _ar = TextEditingController(text: widget.currency?.nameAr ?? '');
    _en = TextEditingController(text: widget.currency?.nameEn ?? '');
    _digits = widget.currency?.minorUnit ?? 2;
    _actor = ref.read(sessionProvider).asData?.value;
    _company = ref.read(selectedCompanyProvider);
  }

  @override
  void dispose() {
    _code.dispose();
    _ar.dispose();
    _en.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    if (!identical(_actor, ref.read(sessionProvider).asData?.value) ||
        _company != ref.read(selectedCompanyProvider)) {
      setState(
        () => _error = 'تغير الحساب أو الشركة؛ أغلق النافذة وأعد المحاولة.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(currencyCatalogRepositoryProvider)
          .save(
            code: _code.text,
            nameAr: _ar.text,
            nameEn: _en.text,
            minorUnit: _digits,
            editing: widget.currency != null,
          );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = error is FormatException ? error.message.toString() : 'تعذر الحفظ. تحقق من عدم تكرار الرمز والصلاحيات واتصال السيرفر عند الحاجة. بقيت المدخلات للمراجعة.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      title: Text(
        widget.currency == null ? 'إضافة عملة جديدة' : 'تعديل أسماء العملة',
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _code,
                  enabled: !_saving && widget.currency == null,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'رمز العملة',
                    hintText: 'رمز من ثلاثة أحرف لاتينية',
                  ),
                  validator: (v) =>
                      RegExp(r'^[A-Za-z]{3}$').hasMatch((v ?? '').trim())
                      ? null
                      : 'أدخل 3 أحرف لاتينية.',
                ),
                TextFormField(
                  controller: _ar,
                  enabled: !_saving,
                  decoration: const InputDecoration(
                    labelText: 'اسم العملة بالعربية',
                  ),
                  validator: _name,
                ),
                TextFormField(
                  controller: _en,
                  enabled: !_saving,
                  decoration: const InputDecoration(
                    labelText: 'اسم العملة بالإنجليزية',
                  ),
                  validator: _name,
                ),
                DropdownButtonFormField<int>(
                  initialValue: _digits,
                  decoration: const InputDecoration(
                    labelText: 'المنازل العشرية',
                    helperText:
                        'تُستخدم لتفسير المبالغ؛ لا يمكن تعديلها بعد التسجيل.',
                    helperMaxLines: 3,
                  ),
                  items: [
                    for (var i = 0; i <= 4; i++)
                      DropdownMenuItem(value: i, child: Text('$i')),
                  ],
                  onChanged: _saving || widget.currency != null
                      ? null
                      : (value) => setState(() => _digits = value!),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('حفظ تعريف العملة'),
        ),
      ],
    ),
  );

  String? _name(String? value) {
    final text = (value ?? '').trim();
    return text.length >= 2 &&
            text.length <= 100 &&
            !RegExp(r'[\x00-\x1f\x7f]').hasMatch(text)
        ? null
        : 'أدخل اسمًا بين حرفين و100 حرف دون محارف تحكم.';
  }
}
