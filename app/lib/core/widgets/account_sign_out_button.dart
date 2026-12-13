import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../localization/app_strings.dart';
import '../routing/unsaved_changes_guard.dart';
import '../session/session_providers.dart';
import '../session/sign_out_action.dart';
import 'package:app/core/widgets/status_snack.dart';

class AccountSignOutButton extends ConsumerStatefulWidget {
  const AccountSignOutButton({super.key, this.compact = false});
  final bool compact;

  @override
  ConsumerState<AccountSignOutButton> createState() =>
      _AccountSignOutButtonState();
}

class _AccountSignOutButtonState extends ConsumerState<AccountSignOutButton> {
  bool _confirming = false;

  Future<void> _run() async {
    final action = ref.read(signOutActionProvider);
    if (_confirming || action.busy) return;
    final user = ref.read(sessionProvider).asData?.value;
    if (user == null) return;
    setState(() => _confirming = true);
    final coordinator = UnsavedChangesHost.maybeOf(context);
    try {
      if (coordinator != null && !await coordinator.confirmIfNeeded(context)) {
        return;
      }
      if (!mounted ||
          !identical(user, ref.read(sessionProvider).asData?.value)) {
        return;
      }
      await action.run();
      if (mounted && ref.read(sessionProvider).asData?.value == null) {
        context.go('/catalog');
      }
    } catch (_) {
      if (mounted) {
        final ar = context.strings.isArabic;
        showAutoSnack(
              context,
              ar
                  ? 'تعذر إكمال تسجيل الخروج؛ أعد المحاولة.'
                  : 'Sign out did not complete. Please retry.',
            );
      }
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(sessionProvider).asData?.value;
    if (user == null) return const SizedBox.shrink();
    final action = ref.watch(signOutActionProvider);
    return ListenableBuilder(
      listenable: action,
      builder: (context, _) {
        final enabled = !action.busy && !_confirming;
        final label = context.strings.signOut;
        if (widget.compact) {
          return IconButton(
            tooltip: label,
            onPressed: enabled ? _run : null,
            icon: const Icon(Icons.logout),
          );
        }
        return Card(
          child: ListTile(
            enabled: enabled,
            leading: const Icon(Icons.logout),
            title: Text(label),
            onTap: enabled ? _run : null,
          ),
        );
      },
    );
  }
}
