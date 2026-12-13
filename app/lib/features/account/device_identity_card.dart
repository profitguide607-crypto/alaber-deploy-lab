import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/localization/app_strings.dart';
import '../../core/session/session_providers.dart';

/// Key material and recovery secrets never appear in the customer interface.
/// Existing signed-key and revocation contracts are unchanged.
class DeviceIdentityCard extends ConsumerWidget {
  const DeviceIdentityCard({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider).asData?.value;
    if (user == null || !user.isLocalOnly || !user.isDeviceCustomer) {
      return const SizedBox.shrink();
    }
    return Card(
      child: ListTile(
        leading: const Icon(Icons.fingerprint),
        title: Text(
          context.strings.isArabic ? 'البصمة مفعّلة' : 'Fingerprint enabled',
        ),
        trailing: const Icon(Icons.check_circle_outline),
      ),
    );
  }
}
