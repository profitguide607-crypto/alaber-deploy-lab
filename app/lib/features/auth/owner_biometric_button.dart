import 'device_auth_failure_message.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/session/session_providers.dart';
import 'package:app/core/widgets/status_snack.dart';

class OwnerBiometricButton extends ConsumerStatefulWidget {
  const OwnerBiometricButton({super.key});
  @override
  ConsumerState<OwnerBiometricButton> createState() =>
      _OwnerBiometricButtonState();
}

class _OwnerBiometricButtonState extends ConsumerState<OwnerBiometricButton> {
  bool busy = false;
  @override
  Widget build(BuildContext context) {
    final user = ref.watch(sessionProvider).asData?.value;
    if (kIsWeb ||
        defaultTargetPlatform != TargetPlatform.android ||
        user == null ||
        !user.isActive ||
        !user.isLocalOnly ||
        !user.isWorkspaceOwner ||
        user.mustChangePassword ||
        user.isCustomerAccount) {
      return const SizedBox.shrink();
    }
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: OutlinedButton.icon(
        key: const Key('enable-owner-biometric'),
        onPressed: busy ? null : enable,
        icon: const Icon(Icons.fingerprint),
        label: Text(busy ? 'جارٍ التفعيل…' : 'تفعيل البصمة'),
      ),
    );
  }

  Future<void> enable() async {
    if (busy) return;
    setState(() => busy = true);
    final actor = ref.read(sessionProvider).asData?.value;
    String? value;
    try {
      value = await showDialog<String>(
        context: context,
        builder: (_) => const _OwnerPasswordDialog(),
      );
      if (!mounted ||
          value == null ||
          value.isEmpty ||
          !identical(actor, ref.read(sessionProvider).asData?.value)) {
        return;
      }
      await ref.read(sessionProvider.notifier).enableOwnOwnerBiometric(value);
      if (mounted &&
          identical(actor, ref.read(sessionProvider).asData?.value)) {
        showAutoSnack(context, 'تم تفعيل البصمة');
      }
    } catch (e) {
      if (!mounted) return;
      final message = deviceAuthFailureMessage(
        e,
        arabic: Localizations.localeOf(context).languageCode == 'ar',
        action: DeviceAuthAction.enroll,
      );
      if (mounted &&
          identical(actor, ref.read(sessionProvider).asData?.value)) {
        showAutoSnack(context, message);
      }
    } finally {
      value = null;
      if (mounted) setState(() => busy = false);
    }
  }
}

class _OwnerPasswordDialog extends StatefulWidget {
  const _OwnerPasswordDialog();
  @override
  State<_OwnerPasswordDialog> createState() => _OwnerPasswordDialogState();
}

class _OwnerPasswordDialogState extends State<_OwnerPasswordDialog> {
  final password = TextEditingController();
  @override
  void dispose() {
    password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('تأكيد هويتك'),
    content: TextField(
      key: const Key('owner-biometric-password'),
      controller: password,
      obscureText: true,
      enableSuggestions: false,
      autocorrect: false,
      autofocus: true,
      decoration: const InputDecoration(labelText: 'كلمة المرور الحالية'),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('إلغاء'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, password.text),
        child: const Text('متابعة'),
      ),
    ],
  );
}
