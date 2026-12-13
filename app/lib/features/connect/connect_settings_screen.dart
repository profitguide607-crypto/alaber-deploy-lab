import 'package:phone_numbers_parser/phone_numbers_parser.dart';

import '../../core/widgets/international_phone_field.dart';
import '../../core/widgets/header_tools.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/localization/app_strings.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../catalog/catalog_repository.dart';
import 'connect_models.dart';
import 'connect_optional_knowledge_fields.dart';
import 'connect_repository.dart';
import 'connect_strings.dart';
import 'connect_assistant_chat_sections.dart';
import 'connect_whatsapp_section.dart';
import 'package:app/core/widgets/status_snack.dart';

part 'connect_settings_steps.dart';

class ConnectSettingsScreen extends ConsumerStatefulWidget {
  const ConnectSettingsScreen({super.key});

  @override
  ConsumerState<ConnectSettingsScreen> createState() =>
      _ConnectSettingsScreenState();
}

class _ConnectSettingsScreenState extends ConsumerState<ConnectSettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  IsoCode _whatsappCountry = IsoCode.YE, _testCountry = IsoCode.YE;
  final _phone = TextEditingController();
  final _assistantName = TextEditingController(text: 'AlABER Assistant');
  final _phoneId = TextEditingController();
  final _wabaId = TextEditingController();
  final _token = TextEditingController();
  final _storeUrl = TextEditingController();
  final _storeKey = TextEditingController();
  final _testPhone = TextEditingController();
  final _welcome = TextEditingController();
  final _nonRegistered = TextEditingController();
  final _returnPolicy = TextEditingController();
  final _paymentMethods = TextEditingController();
  final _shippingZones = TextEditingController();
  final _faqs = TextEditingController();
  final _storefrontUrl = TextEditingController();
  final _appDownloadUrl = TextEditingController();
  final _customPrompt = TextEditingController();
  final _features = <String, bool>{
    'assistant': true,
    'product_explainer': true,
    'payment_guide': true,
    'unregistered_routing': true,
    'whatsapp_autoreply': true,
    'whatsapp_contact': true,
    'reports': false,
  };
  String _locale = 'ye';
  String? _hydratedMerchant;
  int _step = 0;
  bool _busy = false;
  @override
  void dispose() {
    for (final controller in [
      _phone,
      _assistantName,
      _phoneId,
      _wabaId,
      _token,
      _storeUrl,
      _storeKey,
      _testPhone,
      _welcome,
      _nonRegistered,
      _returnPolicy,
      _paymentMethods,
      _shippingZones,
      _faqs,
      _storefrontUrl,
      _appDownloadUrl,
      _customPrompt,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ConnectStrings.of(context);
    final session = ref.watch(sessionProvider).asData?.value;
    final companies = ref.watch(companiesProvider);
    final merchantId = ref.watch(selectedCompanyProvider);
    final canManage =
        session != null &&
        (merchantId == null
            ? session.hasPermissionInAnyCompany('companies:manage')
            : session.hasPermissionFor(merchantId, 'companies:manage'));
    final statusState = merchantId == null
        ? null
        : ref.watch(connectStatusProvider(merchantId));
    final status = statusState?.asData?.value;
    if (merchantId != null &&
        status != null &&
        _hydratedMerchant != merchantId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _hydratedMerchant != merchantId) {
          _hydrate(merchantId, status);
        }
      });
    }
    return Scaffold(
      appBar: AppBar(actions: const [HeaderTools()], title: Text(s.title)),
      body: !canManage
          ? Center(child: Text(context.strings.permissionDenied))
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  s.subtitle,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const ListTile(
                  leading: Icon(Icons.verified_user_outlined),
                  title: Text('رقم المالك ليس ربط Meta كاملاً'),
                  subtitle: Text(
                    'الرابط اليدوي يستخدم رقم شركتك فقط. الإرسال الآلي يتطلب موافقات Meta والتحقق وتهيئة webhook واعتمادات السيرفر؛ لا تدخل الرموز السرية في المحادثات أو تخزنها في المتصفح.',
                  ),
                ),
                const SizedBox(height: 12),
                companies.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (error, _) => TextButton(
                    onPressed: () => ref.invalidate(companiesProvider),
                    child: Text(context.strings.retry),
                  ),
                  data: (items) => DropdownButtonFormField<String>(
                    key: ValueKey(merchantId),
                    initialValue: items.any((item) => item.id == merchantId)
                        ? merchantId
                        : null,
                    decoration: InputDecoration(
                      labelText: context.strings.selectCompany,
                    ),
                    items: items
                        .where(
                          (item) => session.hasPermissionFor(
                            item.id,
                            'companies:manage',
                          ),
                        )
                        .map(
                          (item) => DropdownMenuItem(
                            value: item.id,
                            child: Text(item.nameFor(context.strings.isArabic)),
                          ),
                        )
                        .toList(),
                    onChanged: (value) => ref
                        .read(selectedCompanyProvider.notifier)
                        .select(value),
                  ),
                ),
                if (merchantId == null) ...[
                  const SizedBox(height: 16),
                  Text(s.chooseMerchant),
                ] else ...[
                  const SizedBox(height: 12),
                  const ConnectAssistantChatSections(),
                  ConnectWhatsAppSection(
                    connected: status?.connected == true,
                    active: status?.isActive == true,
                    offlineMessage: status?.isOffline == true
                        ? s.offlineCachedStatus
                        : null,
                    loading: statusState?.isLoading == true,
                    hasError: statusState?.hasError == true,
                    retryLabel: context.strings.retry,
                    onRetry: () => ref.invalidate(connectStatusProvider(merchantId)),
                    child: ConnectWhatsAppStepForm(
                      formKey: _formKey,
                      currentStep: _step,
                      busy: _busy,
                      nextLabel: s.next,
                      saveLabel: s.saveSettings,
                      backLabel: s.back,
                      onStepTapped: (index) => setState(() => _step = index),
                      onContinue: _continue,
                      onCancel: () => setState(
                        () => _step = (_step - 1).clamp(0, 3).toInt(),
                      ),
                      steps: [
                        Step(
                          title: Text(s.stepWhatsApp),
                          isActive: _step >= 0,
                          content: _whatsappStep(s),
                        ),
                        Step(
                          title: Text(s.stepStore),
                          isActive: _step >= 1,
                          content: _storeStep(s),
                        ),
                        Step(
                          title: Text(s.stepMeta),
                          isActive: _step >= 2,
                          content: _metaStep(s),
                        ),
                        Step(
                          title: Text(s.stepReview),
                          isActive: _step >= 3,
                          content: _settingsStep(s, merchantId),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
    );
  }

  Widget _featureSwitch(String label, String key) => SwitchListTile.adaptive(
    contentPadding: EdgeInsets.zero,
    title: Text(label),
    value: _features[key] ?? false,
    onChanged: (value) => setState(() => _features[key] = value),
  );

  Widget _field(
    TextEditingController controller,
    String label, {
    TextInputType? keyboard,
    bool obscure = false,
    bool required = true,
    int maxLines = 1,
    String? Function(String?)? validator,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: controller,
      keyboardType: keyboard,
      obscureText: obscure,
      maxLines: obscure ? 1 : maxLines,
      autocorrect: !obscure,
      enableSuggestions: !obscure,
      decoration: InputDecoration(labelText: label),
      validator:
          validator ??
          (!required
              ? null
              : (value) => (value?.trim().isEmpty ?? true)
                    ? ConnectStrings.of(context).requiredField
                    : null),
    ),
  );

  String? _httpsUrlValidator(String? value, {required = false}) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) {
      return required ? ConnectStrings.of(context).requiredField : null;
    }
    return isValidHttpsUrl(text)
        ? null
        : ConnectStrings.of(context).invalidHttpsUrl;
  }

  String? _whatsappValidator(String? value, {required = false}) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) {
      return required ? ConnectStrings.of(context).requiredField : null;
    }
    return normalizeWhatsAppNumber(text) == null
        ? ConnectStrings.of(context).invalidWhatsappNumber
        : null;
  }

  void _continue() {
    if (_step < 3) {
      setState(() => _step++);
      return;
    }
    final merchantId = ref.read(selectedCompanyProvider);
    if (merchantId != null) _saveAll(merchantId);
  }

  void _hydrate(String merchantId, dynamic status) {
    _hydratedMerchant = merchantId;
    _phone.text = status.whatsappNumber ?? '';
    _assistantName.text = status.assistantName;
    _phoneId.text = status.phoneNumberId ?? '';
    _wabaId.text = status.wabaId ?? '';
    _testPhone.text = status.whatsappNumber ?? '';
    try {
      final saved = status.whatsappNumber as String?;
      if (saved != null && saved.isNotEmpty) {
        final parsed = PhoneNumber.parse(
          saved.startsWith('+') ? saved : '+$saved',
        );
        if (parsed.isValid()) {
          _whatsappCountry = _testCountry = parsed.isoCode;
          _phone.text = _testPhone.text = parsed.nsn;
        }
      }
    } catch (_) {
      /* Keep existing text for correction. */
    }
    _storeUrl.text = status.storeApiUrl ?? '';
    _locale = status.assistantLocale;
    _features
      ..clear()
      ..addAll({
        'assistant': true,
        'product_explainer': true,
        'payment_guide': true,
        'unregistered_routing': true,
        'whatsapp_autoreply': true,
        'whatsapp_contact': true,
        'reports': false,
      })
      ..addAll(status.features);
    final knowledge = status.knowledge;
    _welcome.text = knowledge['welcomeMessage']?.toString() ?? '';
    _nonRegistered.text = knowledge['nonRegisteredMessage']?.toString() ?? '';
    _returnPolicy.text = knowledge['returnPolicy']?.toString() ?? '';
    _paymentMethods.text = knowledge['paymentMethods']?.toString() ?? '';
    _shippingZones.text = knowledge['shippingZones']?.toString() ?? '';
    _storefrontUrl.text = knowledge['storefrontUrl']?.toString() ?? '';
    _appDownloadUrl.text = knowledge['appDownloadUrl']?.toString() ?? '';
    _customPrompt.text = knowledge['customPrompt']?.toString() ?? '';
    final faqs = knowledge['faqs'];
    _faqs.text = faqs is List ? faqs.join('\n') : faqs?.toString() ?? '';
    if (mounted) setState(() {});
  }

  String? _phoneForWhatsApp(String raw, IsoCode country) {
    try {
      return normalizeWhatsAppNumber(
        internationalPhone(raw, country, mobile: false),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _testWhatsApp(String merchantId) {
    final successMessage = ConnectStrings.of(context).testOk;
    return _run(() async {
      final phone = _phoneForWhatsApp(_testPhone.text, _testCountry);
      if (phone == null) {
        _show(ConnectStrings.of(context).invalidWhatsappNumber);
        return;
      }
      await ref.read(connectRepositoryProvider).testWhatsApp(merchantId, phone);
      if (!mounted) return;
      _show(successMessage);
    });
  }

  Future<void> _saveAll(String merchantId) {
    final successMessage = ConnectStrings.of(context).saved;
    return _run(() async {
      if (!_formKey.currentState!.validate()) return;
      final phone = _phoneForWhatsApp(_phone.text, _whatsappCountry);
      if (phone == null) {
        _show(ConnectStrings.of(context).invalidWhatsappNumber);
        return;
      }
      final storeResult = await ref.read(connectRepositoryProvider).saveStore(
        merchantId,
        {
          'storeApiUrl': _storeUrl.text.trim(),
          if (_storeKey.text.isNotEmpty) 'storeApiKey': _storeKey.text,
        },
      );
      await ref.read(connectRepositoryProvider).saveWhatsApp(merchantId, {
        'whatsappNumber': phone,
        'phoneNumberId': _phoneId.text.trim(),
        'wabaId': _wabaId.text.trim(),
        if (_token.text.isNotEmpty) 'accessToken': _token.text,
        'assistantName': _assistantName.text.trim(),
        'assistantLocale': _locale,
        'isActive': true,
      });
      if (!mounted) return;
      _token.clear();
      final knowledgeResult = await ref
          .read(connectRepositoryProvider)
          .saveKnowledge(merchantId, {
            'welcomeMessage': _welcome.text.trim(),
            'nonRegisteredMessage': _nonRegistered.text.trim(),
            'returnPolicy': _returnPolicy.text.trim(),
            'paymentMethods': _paymentMethods.text.trim(),
            'shippingZones': _shippingZones.text.trim(),
            'storefrontUrl': _storefrontUrl.text.trim(),
            'appDownloadUrl': _appDownloadUrl.text.trim(),
            'customPrompt': _customPrompt.text.trim(),
            'faqs': _faqs.text
                .split('\n')
                .map((line) => line.trim())
                .where((line) => line.isNotEmpty)
                .toList(),
            'features': _features,
          });
      if (!mounted) return;
      _storeKey.clear();
      final pending =
          storeResult['local_pending'] == true ||
          knowledgeResult['local_pending'] == true;
      _show(
        pending
            ? ConnectStrings.of(context).savedLocallyPending
            : successMessage,
      );
      ref.invalidate(connectStatusProvider(merchantId));
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (_) {
      if (mounted) _show(ConnectStrings.of(context).genericError);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _show(String message) {
    if (!mounted) return;
    showAutoSnack(context, message);
  }
}
