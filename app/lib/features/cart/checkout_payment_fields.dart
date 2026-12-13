import '../../core/widgets/accessible_payment_text.dart';
import '../../core/widgets/currency_selector.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../catalog/catalog_image_view.dart';
import '../payments/app_launch_connector.dart';
import '../payments/payment_proof_details_fields.dart';
import '../payments/payment_proofs_repository.dart';
import '../../core/localization/app_strings.dart';
import 'package:app/core/widgets/status_snack.dart';

/// Public projection only: never expose ledger balances or private bank records.
class CheckoutPaymentFields extends ConsumerWidget {
  const CheckoutPaymentFields({
    super.key,
    required this.companyId,
    required this.currency,
    this.orderCurrency,
    this.onCurrencyChanged,
    required this.kind,
    required this.methodId,
    required this.reference,
    required this.onMethodChanged,
    required this.enabled,
    this.sender,
    this.attachment,
    this.localProof = false,
  });
  final String companyId, currency, kind;
  final String? orderCurrency;
  final ValueChanged<String?>? onCurrencyChanged;
  final String? methodId;
  final TextEditingController reference;
  final ValueChanged<String?> onMethodChanged;
  final bool enabled;
  final bool localProof;
  final TextEditingController? sender, attachment;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final arabic = context.strings.isArabic;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Builder(
          builder: (context) {
            final methods = kind == 'cod'
                ? const <PaymentMethodOption>[]
                : ref
                          .watch(paymentMethodsProvider(companyId))
                          .asData
                          ?.value
                          .methods ??
                      const <PaymentMethodOption>[];
            final type = kind == 'bank' ? 'bank_transfer' : 'wallet_transfer';
            final codes = <String>{
              orderCurrency ?? currency,
              ...methods
                  .where((m) => m.transferType == type)
                  .map((m) => m.currency)
                  .where((c) => c.isNotEmpty),
            }.toList()..sort();
            final value = codes.contains(currency)
                ? currency
                : (orderCurrency ?? codes.first);
            final foreign = value != (orderCurrency ?? currency);
            return CurrencyCodeField(
              codes: codes,
              value: value,
              label: arabic ? 'عملة الدفع' : 'Payment currency',
              enabled: enabled,
              helperText: foreign
                  ? arabic
                      ? 'الدفع بعملة مختلفة يتطلب تحويلًا معتمدًا. لا يمكن تأكيد الطلب بهذه العملة حاليًا.'
                      : 'Paying in another currency requires an approved exchange. Checkout in this currency is not available yet.'
                  : null,
              onChanged: (value) => onCurrencyChanged?.call(value),
            );
          },
        ),
        if (kind != 'cod') ...[
          const SizedBox(height: 10),
          ref
              .watch(paymentMethodsProvider(companyId))
              .when(
                loading: () => const LinearProgressIndicator(),
                error: (_, _) => TextButton.icon(
                  onPressed: () =>
                      ref.invalidate(paymentMethodsProvider(companyId)),
                  icon: const Icon(Icons.refresh),
                  label: Text(
                    arabic ? 'إعادة تحميل طرق الدفع' : 'Reload payment methods',
                  ),
                ),
                data: (response) {
                  final type = kind == 'bank'
                      ? 'bank_transfer'
                      : 'wallet_transfer';
                  final choices = response.methods
                      .where(
                        (m) => m.transferType == type && m.currency == currency,
                      )
                      .toList();
                  final selected = choices
                      .where((m) => m.id == methodId)
                      .firstOrNull;
                  if (choices.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(
                        arabic
                            ? 'لا توجد طريقة دفع منشورة بعملة الطلب.'
                            : 'No published payment method is available in the order currency.',
                      ),
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DropdownButtonFormField<String>(
                        key: ValueKey(
                          '$kind-$methodId-${choices.map((m) => m.id).join(',')}',
                        ),
                        initialValue: selected?.id,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: kind == 'bank'
                              ? (arabic
                                    ? 'البنك وطريقة التحويل'
                                    : 'Bank and transfer method')
                              : (arabic
                                    ? 'المحفظة وطريقة التحويل'
                                    : 'Wallet and transfer method'),
                          hintText: arabic
                              ? 'اختر من الطرق المعتمدة'
                              : 'Select an approved method',
                        ),
                        items: [
                          for (final method in choices)
                            DropdownMenuItem(
                              value: method.id,
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 28,
                                    height: 28,
                                    child: CatalogImageView(
                                      url: method.iconUrl,
                                      fit: BoxFit.contain,
                                      fallback: Icon(
                                        kind == 'bank'
                                            ? Icons.account_balance_outlined
                                            : Icons
                                                  .account_balance_wallet_outlined,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      method.displayLabel,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                        onChanged: enabled ? onMethodChanged : null,
                      ),
                      if (selected != null) ...[
                        if (selected.destinationName.trim().isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: AccessiblePaymentText(
                              arabic
                              ? 'جهة حساب الشركة المستفيد: ${selected.destinationName}'
                              : 'Beneficiary: ${selected.destinationName}',
                            ),
                          ),
                        if (selected.publicAccount.isNotEmpty)
                          AccessiblePaymentText(
                            arabic
                              ? 'حساب الشركة للتحويل: ${selected.publicAccount}'
                              : 'Company transfer account: ${selected.publicAccount}',
                          ),
                        if (selected.accountHolder.isNotEmpty)
                          AccessiblePaymentText(
                            arabic
                              ? 'صاحب الحساب: ${selected.accountHolder}'
                              : 'Account holder: ${selected.accountHolder}',
                          ),
                        if (selected.publicInstructions.trim().isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: AccessiblePaymentText(
                              selected.publicInstructions,
                            ),
                          ),
                        if (selected.appUrl.isNotEmpty ||
                            selected.storeUrl.isNotEmpty)
                          TextButton.icon(
                            icon: const Icon(Icons.open_in_new),
                            label: Text(
                              arabic ? 'فتح تطبيق الدفع' : 'Open payment app',
                            ),
                            onPressed: !enabled
                                ? null
                                : () async {
                                    final ok =
                                        await AppLaunchConnector.openConfigured(
                                          appUrl: selected.appUrl,
                                          storeUrl: selected.storeUrl,
                                        );
                                    if (!ok && context.mounted) {
                                      showAutoSnack(context, arabic
                                                    ? 'تعذر فتح التطبيق. يمكنك اتباع تعليمات التحويل اليدوي.'
                                                    : 'Could not open the app. You can follow the manual transfer instructions.',);
                                    }
                                  },
                          ),
                        if (localProof && sender != null && attachment != null)
                          PaymentProofDetailsFields(
                            sender: sender!,
                            attachment: attachment!,
                            enabled: enabled,
                            requireSender: selected.requireSenderAccount,
                            requireAttachment: selected.requireAttachment,
                            qrImage: selected.qrImage,
                          ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: reference,
                          enabled: enabled,
                          maxLength: 160,
                          textInputAction: TextInputAction.done,
                          decoration: InputDecoration(
                            labelText: selected.referenceLabel,
                            hintText: arabic
                                ? 'أدخل المرجع الظاهر في إيصال البنك أو المحفظة'
                                : 'Enter the reference shown on your bank or wallet receipt',
                            counterText: '',
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            arabic
                                ? 'يُرسل المرجع للمراجعة ولا يثبت التحويل. لا تُعتمد العملية إلا بعد تحقق مسؤول مخوّل من وصول المبلغ إلى حساب الشركة؛ صورة الإشعار أو QR وحدهما لا يكفيان.'
                                : 'The reference is submitted for review and does not prove payment. Approval requires an authorized reviewer to verify receipt in the company account; a notification image or QR alone is not sufficient.',
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
        ],
      ],
    );
  }
}
