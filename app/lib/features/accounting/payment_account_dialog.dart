import '../search/search_field.dart';
import '../../core/widgets/image_reference_field.dart';
import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/financial_numbers.dart';
import '../../core/theme/brand_components.dart';
import '../../core/widgets/currency_selector.dart';
import '../../core/widgets/guided_text_field.dart';
import 'payment_destination_store.dart';
import 'chart_of_accounts_repository.dart';

final paymentLedgerOptionsProvider =
    FutureProvider.family<List<Map<String, dynamic>>, String>(
      (ref, company) => ref
          .read(chartOfAccountsRepositoryProvider)
          .accounts(company)
          .then(
            (rows) => rows
                .where(
                  (r) =>
                      (r['is_posting'] == true || r['is_posting'] == 1) &&
                      (r['is_active'] == true || r['is_active'] == 1) &&
                      r['account_type'] == 'asset',
                )
                .toList(),
          ),
    );

/// One existing editor for both bank and wallet records; never create a ledger
/// account for each selected currency. Ledgers retain currency-qualified rows.
class PaymentAccountDialog extends ConsumerStatefulWidget {
  const PaymentAccountDialog({
    super.key,
    required this.companyId,
    required this.wallet,
  });
  final String companyId;
  final bool wallet;
  @override
  ConsumerState<PaymentAccountDialog> createState() =>
      _PaymentAccountDialogState();
}

class _PaymentAccountDialogState extends ConsumerState<PaymentAccountDialog> {
  final form = GlobalKey<FormState>();
  final fields = <String, TextEditingController>{
    for (final name in [
      'code',
      'nameAr',
      'nameEn',
      'provider',
      'accountLast4',
      'appUrl',
      'storeUrl',
      'iconUrl',
    ])
      name: TextEditingController(),
  };
  String? ledger;
  Set<String> currencies = {};
  List<String> allowed = [];
  @override
  void dispose() {
    for (final f in fields.values) {
      f.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final options = ref.watch(paymentLedgerOptionsProvider(widget.companyId));
    final db = ref.watch(localDatabaseProvider).asData?.value;
    final company = db == null
        ? null
        : LocalEntityStore(db).get('company', widget.companyId);
    final local = company?['local_only'] == true || company?['local_only'] == 1;
    return AlertDialog(
      title: BrandSectionTitle(widget.wallet ? 'إضافة محفظة' : 'إضافة بنك'),
      content: ResponsiveDialogBody(
        child: Form(
          key: form,
          child: ResponsiveFormGrid(
            mainAxisSize: MainAxisSize.min,
            children: [
              _field('provider', widget.wallet ? 'اسم المحفظة' : 'اسم البنك'),
              _field('code', 'الرمز'),
              _field('nameAr', 'اسم الحساب'),
              _field('nameEn', 'الاسم بالإنجليزية'),
              _field('accountLast4', 'آخر أربعة أرقام', digits: true),
              options.when(
                loading: () => const LinearProgressIndicator(),
                error: (_, _) => TextButton(
                  onPressed: () => ref.invalidate(
                    paymentLedgerOptionsProvider(widget.companyId),
                  ),
                  child: const Text('إعادة تحميل الحسابات'),
                ),
                data: (rows) => DropdownButtonFormField<String>(
                  initialValue: ledger,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'ربط حساب دليل الحسابات',
                    hintText: 'اختر الحساب التحليلي',
                  ),
                  items: [
                    for (final row in rows)
                      DropdownMenuItem(
                        value: '${row['id']}',
                        child: Text(
                          '${row['code']} · ${row['name_ar']}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (id) => setState(() {
                    ledger = id;
                    final row = rows.firstWhere((r) => '${r['id']}' == id);
                    allowed = paymentCurrencyCodes(
                      row['currencies'] ?? row['currency'],
                    );
                    currencies = {};
                  }),
                  validator: (v) =>
                      v == null ? 'اختر حساباً تحليلياً من الدليل.' : null,
                ),
              ),
              const SizedBox(height: 16),
              CurrencyMultiSelect(
                selected: currencies,
                allowedCodes: allowed,
                enabled: ledger != null,
                onChanged: (v) => setState(() => currencies = v),
              ),
              const SizedBox(height: 16),
              _field(
                'appUrl',
                'رابط فتح التطبيق',
                required: false,
                hint: 'رابط التطبيق المعتمد',
              ),
              _field(
                'storeUrl',
                'رابط متجر التطبيقات',
                required: false,
                hint: 'رابط HTTPS',
              ),
              ImageReferenceField(
                key: ValueKey('payment-icon:${widget.companyId}'),
                controller: fields['iconUrl']!,
                allowLocal: local,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: options.hasValue ? _save : null,
          child: const Text('حفظ'),
        ),
      ],
    );
  }

  Widget _field(
    String key,
    String label, {
    bool required = true,
    bool digits = false,
    String? hint,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: ['provider', 'nameAr', 'nameEn', 'code'].contains(key)
        ? SearchField(
            topic: widget.wallet ? 'wallets' : 'banks',
            label: label,
            controller: fields[key]!,
            valueOf: (hit) =>
                hit.values[{
                  'provider': widget.wallet ? 'provider_name' : 'bank_name',
                  'nameAr': 'name_ar',
                  'nameEn': 'name_en',
                  'code': 'code',
                }[key]] ??
                hit.title,
            validator: (value) => required && (value?.trim().isEmpty ?? true)
                ? 'هذا الحقل مطلوب.'
                : null,
          )
        : GuidedTextField(
            controller: fields[key]!,
            label: label,
            hint: hint ?? 'أدخل $label',
            keyboardType: digits ? TextInputType.number : TextInputType.text,
            inputFormatters: digits ? [FinancialInputFormatter()] : null,
            validator: (value) {
              final text = value?.trim() ?? '';
              if (required && text.isEmpty) return 'هذا الحقل مطلوب.';
              if (digits && !RegExp(r'^\d{4}$').hasMatch(text)) {
                return 'أدخل آخر أربعة أرقام.';
              }
              if (text.isNotEmpty &&
                  ['appUrl', 'storeUrl', 'iconUrl'].contains(key)) {
                final uri = Uri.tryParse(text);
                if (uri == null ||
                    uri.scheme.isEmpty ||
                    (key != 'appUrl' &&
                        (uri.scheme != 'https' || uri.host.isEmpty)) ||
                    [
                      'file',
                      'javascript',
                      'data',
                      'intent',
                    ].contains(uri.scheme)) {
                  return 'الرابط غير صالح.';
                }
              }
              return null;
            },
          ),
  );
  Future<void> _save() async {
    if (!form.currentState!.validate()) return;
    if (currencies.isEmpty) {
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('راجع العملات'),
          content: const Text(
            'اختر عملة واحدة على الأقل من عملات حساب الأستاذ.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('حسناً'),
            ),
          ],
        ),
      );
      return;
    }
    final codes = currencies.toList()..sort();
    if (!mounted) return;
    Navigator.pop(context, <String, dynamic>{
      for (final e in fields.entries)
        if (e.key != 'provider') e.key: e.value.text.trim(),
      widget.wallet ? 'providerName' : 'bankName': fields['provider']!.text
          .trim(),
      'ledgerAccountId': ledger,
      'currency': codes.first,
      'supportedCurrencies': codes,
    });
  }
}
