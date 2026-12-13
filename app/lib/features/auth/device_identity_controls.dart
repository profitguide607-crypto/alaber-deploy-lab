import 'device_auth_failure_message.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/localization/app_strings.dart';
import '../../core/session/session_providers.dart';
import '../../core/session/device_identity_service.dart';
import '../../core/theme/app_theme.dart';

class DeviceIdentityControls extends ConsumerStatefulWidget {
  const DeviceIdentityControls({
    required this.identifier,
    required this.disabled,
    this.remember = true,
    this.onBusyChanged,
    this.normalizeIdentifier,
    super.key,
  });
  final TextEditingController identifier;
  final bool disabled, remember;
  final String Function(String)? normalizeIdentifier;
  final ValueChanged<bool>? onBusyChanged;
  @override
  ConsumerState<DeviceIdentityControls> createState() => _DeviceControlsState();
}

Future<LocalIdentityChoice?> chooseLocalIdentity(
  BuildContext context,
  List<LocalIdentityChoice> choices,
) async {
  if (choices.isEmpty) return null;
  if (choices.length == 1) return choices.single;
  return showDialog<LocalIdentityChoice>(
    context: context,
    builder: (c) => SimpleDialog(
      title: Text(context.strings.isArabic ? 'اختر حسابك' : 'Choose account'),
      children: [
        for (var i = 0; i < choices.length; i++)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(c, choices[i]),
            child: Text('${choices[i].label} · ${i + 1}'),
          ),
      ],
    ),
  );
}

class _DeviceControlsState extends ConsumerState<DeviceIdentityControls> {
  bool busy = false;
  String? message;
  @override
  void initState() {
    super.initState();
    widget.identifier.addListener(changed);
  }

  @override
  void didUpdateWidget(covariant DeviceIdentityControls oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.identifier != widget.identifier) {
      oldWidget.identifier.removeListener(changed);
      widget.identifier.addListener(changed);
      message = null;
    }
  }

  void changed() {
    if (mounted) setState(() => message = null);
  }

  @override
  void dispose() {
    widget.identifier.removeListener(changed);
    super.dispose();
  }

  Future<void> login() async {
    if (busy || widget.disabled) return;
    final ar = context.strings.isArabic;
    final input = widget.identifier.text.trim();
    if (input.isEmpty) {
      setState(
        () => message = ar ? 'اكتب الهاتف أو البريد' : 'Enter phone or email',
      );
      return;
    }
    final remember = widget.remember;
    setState(() {
      busy = true;
      message = null;
    });
    widget.onBusyChanged?.call(true);
    try {
      final controller = ref.read(sessionProvider.notifier);
      final matches = await controller.findLocalDeviceIdentities(
        widget.normalizeIdentifier?.call(input) ?? input,
      );
      if (!mounted || widget.identifier.text.trim() != input) return;
      final selected = await chooseLocalIdentity(context, matches);
      if (!mounted || widget.identifier.text.trim() != input) return;
      if (selected == null) {
        if (matches.isEmpty) {
          setState(() => message = ar ? 'استخدم كلمة المرور' : 'Use password');
        }
        return;
      }
      // One tap launches platform verification. A changed contact or a disposed
      // screen cancels publication without exposing a previous user's session.
      await controller.signInWithDeviceIdentity(
        selected.id,
        choosePersistence: () async =>
            mounted && widget.identifier.text.trim() == input ? remember : null,
      );
      if (mounted &&
          ref.read(sessionProvider).asData?.value?.id == selected.id) {
        context.go('/catalog');
      }
    } catch (error) {
      if (mounted) {
        setState(() => message = deviceAuthFailureMessage(error, arabic: ar));
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
        widget.onBusyChanged?.call(false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ar = context.strings.isArabic;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          key: const Key('device-key-login'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(56),
            foregroundColor: AberPalette.success,
            side: const BorderSide(color: AberPalette.success, width: 2),
          ),
          onPressed: busy || widget.disabled ? null : login,
          icon: const Icon(Icons.fingerprint, size: 32),
          label: Text(
            busy
                ? (ar ? 'جارٍ التأكيد…' : 'Verifying…')
                : (ar ? 'الدخول بالبصمة' : 'Fingerprint'),
          ),
        ),
        if (message != null)
          Text(
            message!,
            key: const Key('device-login-message'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ],
    );
  }
}
