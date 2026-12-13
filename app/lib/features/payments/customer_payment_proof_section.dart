import '../../core/widgets/accessible_payment_text.dart';
import '../../core/formatting/financial_numbers.dart';
import 'payment_proof_details_fields.dart';
import '../../core/database/local_database.dart';
import '../../core/networking/api_client.dart';
import '../../core/session/session_providers.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/routing/app_preferences.dart';
import '../catalog/catalog_repository.dart';
import 'payment_proofs_repository.dart';
import 'app_launch_connector.dart';
import 'payment_intents_repository.dart';
import 'package:app/core/widgets/status_snack.dart';

part 'customer_payment_app_launch.dart';
part 'customer_payment_proof_actions.dart';

class CustomerPaymentProofSection extends ConsumerStatefulWidget {
  const CustomerPaymentProofSection({
    required this.companyId,
    required this.invoiceId,
    required this.invoiceStatus,
    required this.totalMinor,
    required this.paidMinor,
    required this.currency,
    required this.onlineAllowed,
    this.localMode = false,
    super.key,
  });

  final String companyId;
  final String invoiceId;
  final String invoiceStatus;
  final int totalMinor;
  final int paidMinor;
  final String currency;
  final bool onlineAllowed;
  final bool localMode;

  @override
  ConsumerState<CustomerPaymentProofSection> createState() =>
      _CustomerPaymentProofSectionState();
}

class _CustomerPaymentProofSectionState
    extends ConsumerState<CustomerPaymentProofSection> {
  final _formKey = GlobalKey<FormState>();
  final _reference = TextEditingController();
  final _sender = TextEditingController();
  final _attachment = TextEditingController();
  final _amount = TextEditingController();
  String? _methodId;
  bool _sending = false;
  bool _launching = false;
  ({String id, String nonce, bool Function() current})? _activePaymentReturn;
  StreamSubscription<Uri>? _appReturn;

  @override
  void initState() {
    super.initState();
    _appReturn = AppLaunchConnector.returns.listen(_handleScopedPaymentReturn);
  }

  @override
  void dispose() {
    _appReturn?.cancel();
    _reference.dispose();
    _sender.dispose();
    _attachment.dispose();
    _amount.dispose();
    super.dispose();
  }

  bool get _arabic => ref.read(localeProvider).languageCode == 'ar';
  int get _outstanding =>
      (widget.totalMinor - widget.paidMinor).clamp(0, widget.totalMinor);
  String _t(String ar, String en) => _arabic ? ar : en;

  @override
  Widget build(BuildContext context) {
    ref.watch(localeProvider);
    ref.watch(sessionProvider);
    ref.watch(localDatabaseProvider);
    final pendingLaunches = ref
        .read(paymentIntentsRepositoryProvider)
        .pendingLaunches(widget.companyId, widget.invoiceId);
    if (!widget.onlineAllowed && !widget.localMode) {
      return _notice(
        _t(
          'إرسال إثبات التحويل متاح عند الاتصال بالإنترنت فقط.',
          'Payment proof submission is available online only.',
        ),
      );
    }
    if (!['issued', 'partially_paid'].contains(widget.invoiceStatus) ||
        _outstanding <= 0) {
      return const SizedBox.shrink();
    }
    final methods = ref.watch(paymentMethodsProvider(widget.companyId));
    final proofs = ref.watch(
      customerPaymentProofsProvider((widget.companyId, widget.invoiceId)),
    );
    final currencies =
        ref.watch(currenciesProvider).asData?.value ?? const <CurrencyUnit>[];
    final unit = currencies
        .where((item) => item.code == widget.currency)
        .firstOrNull;
    final amount =
        unit?.format(_outstanding) ??
        '${widget.currency} ${widget.totalMinor - widget.paidMinor}';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _t('إثبات الدفع بالتحويل', 'Transfer payment proof'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text('${_t('المبلغ المتبقي', 'Outstanding balance')}: $amount'),
            if (pendingLaunches.isNotEmpty)
              ExpansionTile(
                title: Text(
                  _t(
                    'محاولة تطبيق دفع محفوظة — تحتاج مطابقة مستقلة',
                    'Recorded payment app attempt — independent reconciliation required',
                  ),
                ),
                children: [
                  Text(
                    _t(
                      'العودة أو إشعار المزود لا يثبتان التحصيل ولا يفكان حظر إعادة الإطلاق. لا تبدّل الوسيلة أو تكرر الدفع عند الشك.',
                      'A return or provider notice is not an accounting receipt and cannot release the launch hold. Do not switch method or repeat an uncertain payment.',
                    ),
                  ),
                  for (final launch in pendingLaunches)
                    ListTile(
                      title: Text('${launch['intent_id']}'),
                      subtitle: Text(
                        '${launch['package_name']} · ${launch['created_at']}',
                      ),
                    ),
                ],
              ),

            const SizedBox(height: 8),
            proofs.when(
              loading: () => const LinearProgressIndicator(),
              error: (_, _) => TextButton.icon(
                onPressed: () => ref.invalidate(
                  customerPaymentProofsProvider((
                    widget.companyId,
                    widget.invoiceId,
                  )),
                ),
                icon: const Icon(Icons.refresh),
                label: Text(
                  _t(
                    'تعذر تحميل حالة الإثبات؛ أعد المحاولة',
                    'Could not load proof status; retry',
                  ),
                ),
              ),
              data: (items) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final proof in items) _proofStatus(proof, currencies),
                  if (items.any((proof) => proof.status == 'pending'))
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        _t(
                          'يوجد إثبات قيد المراجعة؛ لا ترسل إثباتاً آخر لهذا الرصيد.',
                          'A proof is pending review; do not submit another for this balance.',
                        ),
                      ),
                    ),
                ],
              ),
            ),
            methods.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(12),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (_, _) => TextButton(
                onPressed: () =>
                    ref.invalidate(paymentMethodsProvider(widget.companyId)),
                child: Text(
                  _t(
                    'تعذر تحميل طرق الدفع؛ أعد المحاولة',
                    'Could not load payment methods; retry',
                  ),
                ),
              ),
              data: (response) {
                final eligible = response.methods
                    .where((method) => method.currency == widget.currency)
                    .toList(growable: false);
                final pending =
                    proofs.asData?.value.any(
                      (proof) => proof.status == 'pending',
                    ) ??
                    false;
                if (!response.retentionConfigured || eligible.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _t(
                        'لا توجد طريقة تحويل مفعلة لهذه العملة حالياً. يرجى التواصل مع الشركة.',
                        'No active transfer method is configured for this currency. Contact the company.',
                      ),
                    ),
                  );
                }
                if (pending) return const SizedBox.shrink();
                final selected = eligible.any((item) => item.id == _methodId)
                    ? _methodId
                    : eligible.first.id;
                final method = eligible.firstWhere(
                  (item) => item.id == selected,
                );
                return Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 12),
                      if (method.destinationName.isNotEmpty)
                        AccessiblePaymentText(method.destinationName),
                      if (method.publicAccount.isNotEmpty)
                        AccessiblePaymentText(
                          'حساب الشركة للتحويل: ${method.publicAccount}',
                        ),
                      if (method.accountHolder.isNotEmpty)
                        AccessiblePaymentText(
                          'صاحب الحساب: ${method.accountHolder}',
                        ),
                      if (method.publicInstructions.isNotEmpty)
                        Text(method.publicInstructions),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        initialValue: selected,
                        decoration: InputDecoration(
                          labelText: _t('طريقة التحويل', 'Transfer method'),
                        ),
                        items: [
                          for (final item in eligible)
                            DropdownMenuItem(
                              value: item.id,
                              child: Text(item.displayLabel),
                            ),
                        ],
                        onChanged: _sending
                            ? null
                            : (value) => setState(() => _methodId = value),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed:
                            _sending ||
                                _launching ||
                                widget.localMode ||
                                pendingLaunches.isNotEmpty
                            ? null
                            : () => _launchPaymentApp(selected!, _outstanding),
                        icon: const Icon(Icons.open_in_new),
                        label: Text(
                          _t(
                            'فتح تطبيق البنك أو المحفظة',
                            'Open bank or wallet app',
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (widget.localMode)
                        PaymentProofDetailsFields(
                          sender: _sender,
                          attachment: _attachment,
                          enabled: !_sending,
                          requireSender: method.requireSenderAccount,
                          requireAttachment: method.requireAttachment,
                          qrImage: method.qrImage,
                          amount: _amount,
                          minorUnit:
                              unit?.minorUnit ??
                              (widget.currency == 'YER' ? 0 : 2),
                          outstanding: _outstanding,
                          currency: widget.currency,
                        ),
                      TextFormField(
                        controller: _reference,
                        maxLength: 160,
                        textInputAction: TextInputAction.done,
                        decoration: InputDecoration(
                          labelText: method.referenceLabel,
                          hintText: _t(
                            'أدخل المرجع الظاهر في إيصال التحويل',
                            'Enter the reference shown by your transfer provider',
                          ),
                        ),
                        validator: (value) {
                          final text = value?.trim() ?? '';
                          if (text.length < 2) {
                            return _t(
                              'المرجع مطلوب (حرفان على الأقل)',
                              'Enter at least 2 characters',
                            );
                          }
                          if (text.length > 160) {
                            return _t(
                              'الحد الأقصى 160 حرفاً',
                              'Maximum 160 characters',
                            );
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 8),
                      FilledButton.icon(
                        onPressed: _sending ? null : () => _submit(selected!),
                        icon: _sending
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.send_outlined),
                        label: Text(_t('إرسال للمراجعة', 'Submit for review')),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _t(
                          'الإرسال لا يسجل دفعة ولا يغلق الفاتورة؛ سيحدث ذلك بعد اعتماد الشركة.',
                          'Submission is not a payment or invoice settlement; posting occurs only after company approval.',
                        ),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
