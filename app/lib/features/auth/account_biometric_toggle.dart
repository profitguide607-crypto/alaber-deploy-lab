import 'device_auth_failure_message.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/session/session_providers.dart';
import 'package:app/core/widgets/status_snack.dart';

/// Optional fingerprint for a signed-in customer or merchant. Password stays the
/// default factor; this only enables or disables the extra factor and never
/// asks for, replaces or invalidates the password.
class AccountBiometricToggle extends ConsumerStatefulWidget {
  const AccountBiometricToggle({super.key});
  @override
  ConsumerState<AccountBiometricToggle> createState() =>
      _AccountBiometricToggleState();
}

class _AccountBiometricToggleState extends ConsumerState<AccountBiometricToggle> {
  bool _busy = false;
  bool _enabled = false;
  bool _known = false;

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(sessionProvider).asData?.value;
    final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    final allowed =
        android &&
        user != null &&
        user.isActive &&
        user.isLocalOnly &&
        !user.isGuest &&
        !user.isWorkspaceOwner &&
        !user.mustChangePassword;
    if (!allowed) return const SizedBox.shrink();
    if (!_known) return _loader();
    return Card(
      key: const Key('account-biometric-panel'),
      child: Column(
        children: [
          SwitchListTile.adaptive(
            key: const Key('account-biometric-toggle'),
            value: _enabled,
            onChanged: _busy ? null : (value) => _apply(value),
            title: const Text('تفعيل البصمة'),
            secondary: const Icon(Icons.fingerprint),
          ),
          if (_busy) const LinearProgressIndicator(),
        ],
      ),
    );
  }

  Widget _loader() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    return const SizedBox(height: 48, child: LinearProgressIndicator());
  }

  Future<void> _load() async {
    if (_known) return;
    final value = await ref
        .read(sessionProvider.notifier)
        .accountBiometricEnabled();
    if (!mounted) return;
    setState(() {
      _enabled = value;
      _known = true;
    });
  }

  Future<void> _apply(bool value) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final notifier = ref.read(sessionProvider.notifier);
      if (value) {
        await notifier.enableAccountBiometric();
      } else {
        await notifier.disableAccountBiometric();
      }
      final now = await notifier.accountBiometricEnabled();
      if (!mounted) return;
      setState(() => _enabled = now);
      showAutoSnack(context, now ? 'تم تفعيل البصمة' : 'تم تعطيل البصمة');
    } catch (e) {
      if (!mounted) return;
      showAutoSnack(context, deviceAuthFailureMessage(
              e,
              arabic: Localizations.localeOf(context).languageCode == 'ar',
              action: DeviceAuthAction.enroll,
            ),);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}
