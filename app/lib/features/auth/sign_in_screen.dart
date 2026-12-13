import 'package:phone_numbers_parser/phone_numbers_parser.dart';

import '../../core/widgets/international_phone_field.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/localization/app_strings.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import 'login_backdrop.dart';
import '../../core/theme/app_theme.dart';
import '../catalog/catalog_repository.dart';
import 'auth_repository.dart';
import 'sign_in_portal_widgets.dart';
import 'login_hero_icons.dart';
import 'session_startup_panel.dart';
import 'device_identity_controls.dart';
import '../../core/session/session_startup_progress.dart';
import 'package:app/core/widgets/status_snack.dart';

class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _form = GlobalKey<FormState>();
  final _identifier = TextEditingController();
  final _password = TextEditingController();
  IsoCode _country = IsoCode.YE;
  bool _remember = true;
  bool _hintApplied = false;
  bool _hidePassword = true;
  bool _submitting = false;

  @override
  void dispose() {
    _identifier.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final session = ref.watch(sessionProvider);
    final actor = session.asData?.value;
    final hint = ref.read(sessionProvider.notifier).rememberedDeviceContact;
    if (!_hintApplied && !session.isLoading && hint != null) {
      _hintApplied = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _identifier.text.isEmpty) _identifier.text = hint;
      });
    }
    final canChooseCompany =
        actor != null &&
        actor.isActive &&
        !actor.isGuest &&
        !actor.mustChangePassword &&
        (actor.isWorkspaceOwner ||
            actor.hasPermissionInAnyCompany('companies:manage'));
    // The storefront company filter is visible on the sign-in screen again.
    // Pre-authentication it lists the local company directory only; the
    // privileged `companies:manage` filter still narrows it for an actor.
    final companies = ref.watch(companiesProvider).whenData(
      (items) => canChooseCompany
          ? items
                .where(
                  (item) => actor.hasPermissionFor(item.id, 'companies:manage'),
                )
                .toList()
          : items,
    );
    final selectedCompany = ref.watch(selectedCompanyProvider);
    final busy = session.isLoading || _submitting;
    final error = session.hasError ? authErrorMessage(session.error!) : null;
    final wide = MediaQuery.sizeOf(context).width >= 900;

    return Scaffold(
      body: Stack(
        children: [
          const LoginBackdrop(),
          const LoginHeroIcons(),
          SafeArea(
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: wide ? 48 : 20,
                vertical: wide ? 36 : 20,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1180),
                child: Column(
                  children: [
                    _topBar(context, strings),
                    const SizedBox(height: 20),
                    wide
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                child: SignInBrandPanel(
                                  isArabic: strings.isArabic,
                                  companyNameAr: _pickedCompanyName(
                                    companies,
                                    selectedCompany,
                                    arabic: true,
                                  ),
                                  companyNameEn: _pickedCompanyName(
                                    companies,
                                    selectedCompany,
                                    arabic: false,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 56),
                              SizedBox(
                                width: 440,
                                child: _formCard(
                                  context,
                                  strings,
                                  companies,
                                  selectedCompany,
                                  busy,
                                  error,
                                  canChooseCompany,
                                ),
                              ),
                            ],
                          )
                        : _formCard(
                            context,
                            strings,
                            companies,
                            selectedCompany,
                            busy,
                            error,
                            canChooseCompany,
                          ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _topBar(BuildContext context, AppStrings strings) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Expanded(
        child: Text(
          'Yemen fast',
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            color: const Color(0xFFFFD866),
            fontWeight: FontWeight.w900,
            letterSpacing: 1.4,
          ),
        ),
      ),
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.white,
          side: const BorderSide(color: Colors.white70),
        ),
        onPressed: () => ref.read(localeProvider.notifier).toggle(),
        icon: const Icon(Icons.language, size: 18),
        label: Text(strings.switchLanguage),
      ),
    ],
  );

  /// R170: اسم الشركة المشغّلة من بياناتها (عربي/إنجليزي) لعرضه على لوحة
  /// الدخول — يقرأ من الكيان نفسه المُزامَن، ويعيد null إن لم تتوفر بيانات.
  String? _pickedCompanyName(
    AsyncValue<List<StoreCompany>> companies,
    String? selectedCompany, {
    required bool arabic,
  }) {
    final data = companies.asData?.value;
    if (data == null || data.isEmpty) return null;
    final match = selectedCompany == null
        ? null
        : data.where((item) => item.id == selectedCompany).firstOrNull;
    final company = match ?? data.first;
    final value = (arabic ? company.nameAr : company.nameEn).trim();
    return value.isEmpty ? null : value;
  }

  Widget _formCard(
    BuildContext context,
    AppStrings strings,
    AsyncValue<List<StoreCompany>> companies,
    String? selectedCompany,
    bool busy,
    String? error,
    bool canChooseCompany,
  ) => Card(
    elevation: 10,
    shadowColor: AberPalette.navy.withValues(alpha: 0.16),
    child: Padding(
      padding: EdgeInsets.all(
        MediaQuery.sizeOf(context).width < 380
            ? 18
            : MediaQuery.sizeOf(context).width < 600
            ? 22
            : 28,
      ),
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    strings.signIn,
                    style: Theme.of(context).textTheme.headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w900),
                  ),
                ),
                IconButton(
                  key: const Key('unified-register-link'),
                  tooltip: strings.isArabic ? 'حسابي' : 'My account',
                  onPressed: busy
                      ? null
                      : () async {
                          try {
                            await ref
                                .read(sessionProvider.notifier)
                                .enterGuest();
                            if (context.mounted) context.go('/account');
                          } catch (_) {
                            if (context.mounted) {
                              showAutoSnack(context, strings.isArabic
                                        ? 'تعذر فتح حسابي'
                                        : 'Unable to open account',);
                            }
                          }
                        },
                  icon: const Icon(Icons.person_add_alt_1),
                ),
              ],
            ),
            const SizedBox(height: 18),
            _companyPicker(context, strings, companies, selectedCompany),
            const SizedBox(height: 12),
            InternationalPhoneField(
              controller: _identifier,
              country: _country,
              onCountry: (v) => setState(() => _country = v),
              label: strings.isArabic ? 'الهاتف أو البريد' : 'Phone or email',
              allowEmail: true,
              allowLegacyIdentifier: true,
              enabled: !busy,
            ),
            const SizedBox(height: 12),
            TextFormField(
              enabled: !busy,
              controller: _password,
              obscureText: _hidePassword,
              autofillHints: const [AutofillHints.password],
              decoration: InputDecoration(
                labelText: strings.password,
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  tooltip: _hidePassword
                      ? (strings.isArabic
                            ? 'إظهار كلمة المرور'
                            : 'Show password')
                      : (strings.isArabic
                            ? 'إخفاء كلمة المرور'
                            : 'Hide password'),
                  onPressed: () =>
                      setState(() => _hidePassword = !_hidePassword),
                  icon: Icon(
                    _hidePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
              validator: (value) =>
                  value == null || value.isEmpty ? strings.password : null,
              onFieldSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 10),
            // Optional third factor, directly under the password: the order is
            // identifier -> password (default) -> fingerprint.
            DeviceIdentityControls(
              identifier: _identifier,
              normalizeIdentifier: _loginIdentifier,
              disabled: busy,
              remember: _remember,
              onBusyChanged: (value) {
                if (mounted) setState(() => _submitting = value);
              },
            ),
            const SizedBox(height: 14),
            const SizedBox(height: 6),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _remember,
              onChanged: busy
                  ? null
                  : (value) => setState(() => _remember = value ?? false),
              title: Text(strings.rememberMe),
              controlAffinity: ListTileControlAffinity.leading,
            ),
            if (busy)
              SessionStartupPanel(
                progress: ref.watch(sessionStartupProgressProvider),
                arabic: strings.isArabic,
              ),
            if (error != null) _errorMessage(context, strings, error),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: busy ? null : _submit,
              icon: const Icon(Icons.login),
              label: busy
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(strings.signIn),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: busy
                  ? null
                  : () async {
                      try {
                        await ref.read(sessionProvider.notifier).enterGuest();
                        if (context.mounted) context.go('/catalog');
                      } catch (_) {
                        if (context.mounted) {
                          showAutoSnack(context, 'دخول الزائر غير متاح حالياً.');
                        }
                      }
                    },
              icon: const Icon(Icons.storefront_outlined),
              label: Text(
                strings.isArabic
                    ? 'دخول كعميل (زائر)'
                    : 'Enter as customer (guest)',
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _companyPicker(
    BuildContext context,
    AppStrings strings,
    AsyncValue<List<StoreCompany>> companies,
    String? selectedCompany,
  ) => companies.when(
    loading: () => InputDecorator(
      decoration: InputDecoration(
        labelText: strings.isArabic ? 'الشركة' : 'Company',
        prefixIcon: const Icon(Icons.business_outlined),
      ),
      child: const LinearProgressIndicator(),
    ),
    error: (_, _) => InputDecorator(
      decoration: InputDecoration(
        labelText: strings.isArabic ? 'الشركة' : 'Company',
        prefixIcon: const Icon(Icons.business_outlined),
      ),
      child: Text(strings.isArabic ? 'الشركة' : 'Company'),
    ),
    data: (items) {
      final unique = <String, StoreCompany>{};
      for (final item in items) {
        final key = item.id;
        if (key.isNotEmpty) unique.putIfAbsent(key, () => item);
      }
      final values = unique.values.toList();
      return DropdownButtonFormField<String>(
        key: ValueKey(selectedCompany),
        initialValue: values.any((item) => item.id == selectedCompany)
            ? selectedCompany
            : null,
        decoration: InputDecoration(
          labelText: strings.isArabic ? 'الشركة' : 'Company',
          prefixIcon: const Icon(Icons.business_outlined),
        ),
        items: [
          DropdownMenuItem<String>(
            value: null,
            child: Text(
              strings.isArabic ? 'كل الشركات' : 'All companies',
            ),
          ),
          ...values.map(
            (item) => DropdownMenuItem<String>(
              value: item.id,
              child: Text(
                '${item.nameFor(strings.isArabic)} · ${item.currency}',
              ),
            ),
          ),
        ],
        onChanged: (value) =>
            ref.read(selectedCompanyProvider.notifier).select(value),
      );
    },
  );

  Widget _errorMessage(BuildContext context, AppStrings strings, String error) {
    final ar = strings.isArabic;
    final message = switch (error) {
      'invalid_credentials' =>
        ar ? 'تحقق من بيانات الدخول' : 'Check your details',
      'account_inactive' => ar ? 'الحساب موقوف' : 'Account disabled',
      'offline_credentials_not_available' =>
        ar ? 'الحساب غير موجود' : 'Account not found',
      'workspace_in_use' =>
        ar ? 'أغلق نافذة التطبيق الأخرى' : 'Close the other app window',
      'workspace_secure_context_required' || 'workspace_lock_unavailable' =>
        ar ? 'افتح التطبيق بمتصفح مدعوم' : 'Use a supported browser',
      'workspace_open_timed_out' || 'workspace_open_cleanup_failed' =>
        ar
            ? 'أعد فتح التطبيق دون مسح البيانات'
            : 'Reopen the app without clearing data',
      'device_authentication_required' =>
        ar ? 'استخدم البصمة' : 'Use fingerprint',
      'ambiguous_login_identifier' =>
        ar ? 'اختر حسابك بالبصمة' : 'Select your account with fingerprint',
      'network_error' => ar ? 'تحقق من الاتصال' : 'Check connection',
      _ => ar ? 'تعذر الدخول. أعد المحاولة' : 'Unable to sign in. Retry',
    };
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(
        message,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    );
  }

  String _loginIdentifier(String value) {
    try {
      return internationalPhone(value, _country);
    } catch (_) {
      return value.trim();
    }
  }

  Future<void> _submit() async {
    if (_submitting ||
        ref.read(sessionProvider).isLoading ||
        !_form.currentState!.validate()) {
      return;
    }
    final identifier = _loginIdentifier(_identifier.text);
    final password = _password.text;
    final remember = _remember;
    setState(() => _submitting = true);
    try {
      FocusScope.of(context).unfocus();
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      await ref
          .read(sessionProvider.notifier)
          .signIn(identifier, password, remember: remember);
      if (!mounted) return;
      final user = ref.read(sessionProvider).asData?.value;
      if (user == null) return;
      context.go(user.mustChangePassword ? '/change-password' : '/catalog');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }
}
