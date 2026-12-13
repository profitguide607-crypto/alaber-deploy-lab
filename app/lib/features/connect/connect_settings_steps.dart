part of 'connect_settings_screen.dart';

// ignore_for_file: invalid_use_of_protected_member
extension _ConnectSettingsSteps on _ConnectSettingsScreenState {
  Widget _whatsappStep(ConnectStrings s) => Column(
    children: [
      InternationalPhoneField(
        controller: _phone,
        country: _whatsappCountry,
        onCountry: (v) => setState(() => _whatsappCountry = v),
        enabled: !_busy,
        label: s.whatsappNumber,
        mobile: false,
        validator: (v) => _whatsappValidator(v, required: true),
      ),
      _field(_assistantName, s.assistantName),
      DropdownButtonFormField<String>(
        initialValue: _locale,
        decoration: InputDecoration(labelText: s.locale),
        items: [
          DropdownMenuItem(value: 'ye', child: Text(s.dialectYe)),
          DropdownMenuItem(value: 'sa', child: Text(s.dialectSa)),
          DropdownMenuItem(value: 'eg', child: Text(s.dialectEg)),
          DropdownMenuItem(value: 'en', child: Text(s.english)),
        ],
        onChanged: (value) => setState(() => _locale = value ?? 'ye'),
      ),
    ],
  );

  Widget _storeStep(ConnectStrings s) => Column(
    children: [
      _field(
        _storeUrl,
        s.storeApiUrl,
        keyboard: TextInputType.url,
        validator: (value) => _httpsUrlValidator(value, required: true),
      ),
      _field(_storeKey, s.storeApiKey, obscure: true, required: false),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: Text(s.storeCheckedOnSave),
      ),
    ],
  );

  Widget _metaStep(ConnectStrings s) => Column(
    children: [
      _field(_phoneId, s.phoneNumberId),
      _field(_wabaId, s.wabaId),
      _field(_token, s.accessToken, obscure: true, required: false),
      const SizedBox(height: 8),
      // لا زر ميت: هذا سطر إعلامي يوضّح القناة البديلة المتاحة الآن،
      // بدل زر معطّل يوهم المستخدم بقدرة غير موجودة.
      Row(
        children: [
          Icon(
            Icons.info_outline,
            size: 18,
            color: Theme.of(context).colorScheme.outline,
          ),
          const SizedBox(width: 8),
          Expanded(child: Text('${s.oauth}: ${s.oauthUnavailable}')),
        ],
      ),
    ],
  );

  Widget _settingsStep(ConnectStrings s, String merchantId) => Column(
    children: [
      InternationalPhoneField(
        controller: _testPhone,
        country: _testCountry,
        onCountry: (v) => setState(() => _testCountry = v),
        enabled: !_busy,
        label: s.testMessageTo,
        mobile: false,
        optional: true,
      ),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: OutlinedButton.icon(
          onPressed: _busy ? null : () => _testWhatsApp(merchantId),
          icon: const Icon(Icons.send_outlined),
          label: Text(s.sendTest),
        ),
      ),
      const Divider(height: 28),
      _featureSwitch(s.assistantEnabled, 'assistant'),
      _featureSwitch(s.featureProduct, 'product_explainer'),
      _featureSwitch(s.featurePayment, 'payment_guide'),
      _featureSwitch(s.featureUnregistered, 'unregistered_routing'),
      _featureSwitch(s.featureWhatsApp, 'whatsapp_autoreply'),
      _featureSwitch(s.featureWhatsAppContact, 'whatsapp_contact'),
      _featureSwitch(s.featureReports, 'reports'),
      _field(_welcome, s.welcomeMessage, required: false, maxLines: 3),
      _field(
        _nonRegistered,
        s.nonRegisteredMessage,
        required: false,
        maxLines: 3,
      ),
      ConnectOptionalKnowledgeFields(
        storefrontUrl: _storefrontUrl,
        appDownloadUrl: _appDownloadUrl,
        customPrompt: _customPrompt,
        strings: s,
      ),
      _field(_paymentMethods, s.paymentMethods, required: false, maxLines: 2),
      _field(_shippingZones, s.shippingZones, required: false, maxLines: 2),
      _field(_returnPolicy, s.returnPolicy, required: false, maxLines: 3),
      _field(_faqs, s.faqs, required: false, maxLines: 4),
    ],
  );
}
