import 'device_auth_failure_message.dart';

import 'package:phone_numbers_parser/phone_numbers_parser.dart';

import '../../core/widgets/international_phone_field.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/session/device_identity_service.dart';
import '../../core/session/session_providers.dart';
import '../../core/localization/app_strings.dart';

class UnifiedRegistrationScreen extends ConsumerStatefulWidget {
  const UnifiedRegistrationScreen({super.key});
  @override
  ConsumerState<UnifiedRegistrationScreen> createState() =>
      _UnifiedRegistrationState();
}

class _UnifiedRegistrationState
    extends ConsumerState<UnifiedRegistrationScreen> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController(), phone = TextEditingController();
  final password = TextEditingController();
  bool busy = false;
  IsoCode country = IsoCode.YE;
  String kind = 'customer';
  String? error;
  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy || !form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await ref
          .read(sessionProvider.notifier)
          .registerCustomer(
            name: name.text,
            contact: phone.text.contains('@')
                ? DeviceIdentityLookup.contact(phone.text)
                : internationalPhone(phone.text, country),
            password: password.text,
            biometric: false,
            accountKind: kind,
          );
      password.clear();
      if (mounted &&
          ref.read(sessionProvider).asData?.value?.isGuest == false) {
        context.go('/account');
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => error = deviceAuthFailureMessage(
            e,
            arabic: context.strings.isArabic,
            action: DeviceAuthAction.register,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ar = context.strings.isArabic;
    return Scaffold(
      appBar: AppBar(title: Text(ar ? 'إنشاء حساب' : 'Create account')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Form(
                key: form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SegmentedButton<String>(
                      key: const Key('registration-kind'),
                      segments: [
                        ButtonSegment(
                          value: 'customer',
                          label: Text(ar ? 'عميل' : 'Customer'),
                          icon: const Icon(Icons.person_outline),
                        ),
                        ButtonSegment(
                          value: 'merchant',
                          label: Text(ar ? 'تاجر' : 'Merchant'),
                          icon: const Icon(Icons.storefront_outlined),
                        ),
                      ],
                      selected: {kind},
                      onSelectionChanged: busy
                          ? null
                          : (v) => setState(() => kind = v.single),
                    ),
                    if (kind == 'merchant')
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          ar
                              ? 'التاجر يحتاج موافقة'
                              : 'Merchant approval required',
                        ),
                      ),
                    const SizedBox(height: 16),
                    TextFormField(
                      key: const Key('registration-name'),
                      controller: name,
                      enabled: !busy,
                      maxLength: 120,
                      decoration: InputDecoration(
                        labelText: ar ? 'الاسم' : 'Name',
                      ),
                      autofillHints: const [AutofillHints.name],
                      validator: (v) => v == null || v.trim().length < 2
                          ? (ar ? 'اكتب الاسم' : 'Enter name')
                          : null,
                    ),
                    InternationalPhoneField(
                      fieldKey: const Key('registration-phone'),
                      controller: phone,
                      country: country,
                      onCountry: (v) => setState(() {
                        country = v;
                        error = null;
                      }),
                      label: ar ? 'الهاتف أو البريد' : 'Phone or email',
                      allowEmail: true,
                      enabled: !busy,
                      validator: (v) {
                        try {
                          DeviceIdentityLookup.contact(v ?? '');
                          return null;
                        } catch (_) {
                          return ar
                              ? 'تحقق من الهاتف أو البريد'
                              : 'Check phone or email';
                        }
                      },
                    ),
                    // Registration is password-only. Fingerprint is optional
                    // afterwards, from the change-password screen.
                    TextFormField(
                        key: const Key('registration-network-password'),
                        controller: password,
                        enabled: !busy,
                        obscureText: true,
                        autofillHints: const [AutofillHints.newPassword],
                        decoration: InputDecoration(
                          labelText: ar ? 'كلمة المرور' : 'Password',
                        ),
                        validator: (v) =>
                            v == null || v.length < 12 || v.length > 256
                            ? (ar
                                  ? '12 حرفًا على الأقل'
                                  : 'At least 12 characters')
                            : null,
                      ),
                    if (error != null)
                      Text(
                        error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      key: const Key('registration-submit'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                      ),
                      onPressed: busy ? null : submit,
                      icon: const Icon(Icons.person_add_alt_1),
                      label: Text(
                        busy
                            ? (ar ? 'جارٍ التسجيل…' : 'Creating…')
                            : (ar ? 'إنشاء حساب' : 'Create account'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
