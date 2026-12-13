import 'account_biometric_toggle.dart';
import 'owner_biometric_button.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/localization/app_strings.dart';
import '../../core/session/session_providers.dart';
import 'package:app/core/widgets/status_snack.dart';

class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  ConsumerState<ChangePasswordScreen> createState() =>
      _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _currentPassword = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _hideCurrentPassword = true;
  bool _hidePassword = true;
  bool _hideConfirmation = true;
  bool _busy = false;

  @override
  void dispose() {
    _currentPassword.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final user = ref.watch(sessionProvider).asData?.value;
    final isLocalAccount = user?.isLocalOnly ?? true;
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        s.changePassword,
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 12),
                      if (user?.mustChangePassword == true)
                        Text(s.changePasswordRequired),
                      const OwnerBiometricButton(),
                      const AccountBiometricToggle(),
                      const SizedBox(height: 20),
                      if (!isLocalAccount) ...[
                        TextFormField(
                          controller: _currentPassword,
                          obscureText: _hideCurrentPassword,
                          autofocus: false,
                          decoration: InputDecoration(
                            labelText: s.isArabic
                                ? 'كلمة المرور الحالية'
                                : 'Current password',
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              onPressed: () => setState(
                                () => _hideCurrentPassword =
                                    !_hideCurrentPassword,
                              ),
                              icon: Icon(
                                _hideCurrentPassword
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                            ),
                          ),
                          validator: (value) => value == null || value.isEmpty
                              ? (s.isArabic
                                    ? 'اكتب كلمة المرور الحالية'
                                    : 'Enter current password')
                              : null,
                        ),
                        const SizedBox(height: 12),
                      ],
                      TextFormField(
                        controller: _password,
                        obscureText: _hidePassword,
                        autofocus: false,
                        decoration: InputDecoration(
                          labelText: s.newPassword,
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            onPressed: () =>
                                setState(() => _hidePassword = !_hidePassword),
                            icon: Icon(
                              _hidePassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                        validator: (value) => value == null || value.length < 8
                            ? s.passwordRequirements
                            : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _confirmation,
                        obscureText: _hideConfirmation,
                        decoration: InputDecoration(
                          labelText: s.confirmPassword,
                          prefixIcon: const Icon(Icons.lock_reset_outlined),
                          suffixIcon: IconButton(
                            onPressed: () => setState(
                              () => _hideConfirmation = !_hideConfirmation,
                            ),
                            icon: Icon(
                              _hideConfirmation
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                        validator: (value) =>
                            value != _password.text ? s.passwordMismatch : null,
                      ),
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: _busy ? null : _submit,
                        child: _busy
                            ? const SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(s.savePassword),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        isLocalAccount
                            ? s.localPasswordNotice
                            : (s.isArabic
                                  ? 'يلزم الاتصال لتحديث كلمة المرور.'
                                  : 'Connect to update your password.'),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _submit() async {
    final s = context.strings;
    if (_busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    setState(() => _busy = true);
    final user = ref.read(sessionProvider).asData?.value;
    await ref
        .read(sessionProvider.notifier)
        .changePassword(
          currentPassword: user?.isLocalOnly == true
              ? null
              : _currentPassword.text,
          newPassword: _password.text,
        );
    if (!mounted) return;
    final state = ref.read(sessionProvider);
    if (state.hasError) {
      setState(() => _busy = false);
      showAutoSnack(context, state.error is StateError &&
                    (state.error as StateError).message ==
                        'current_password_required'
                ? (s.isArabic
                      ? 'اكتب كلمة المرور الحالية'
                      : 'Enter current password')
                : context.strings.networkError,);
      return;
    }
    context.go('/catalog');
  }
}
