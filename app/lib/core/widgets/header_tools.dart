import '../localization/app_strings.dart';

import 'package:go_router/go_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../session/session_providers.dart';
import '../routing/app_preferences.dart';
import '../authorization/permission_policy.dart';
import '../sync/sync_providers.dart';
import 'sync_lamp.dart';
import '../../features/connect/connect_header_button.dart';
import '../../features/search/search_screen.dart';
export 'sync_lamp.dart' show SyncLampState, syncLampState, syncLampColor;

/// Header-only controls. Never starts sync, changes network mode or grants access.
class HeaderTools extends ConsumerWidget {
  const HeaderTools({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider).asData?.value;
    if (user == null || !user.isActive || user.mustChangePassword) {
      return const SizedBox.shrink();
    }
    // Preserve the existing shell-owned lifecycle. A standalone read-only
    // management screen must not initialize transports just to paint icons.
    if (!ref.exists(syncRuntimeProvider)) return const SizedBox.shrink();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!user.isGuest && ref.watch(networkSettingsProvider).allowsNetwork)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: SyncLamp(),
          ),
        if (user.isGuest)
          IconButton(
            tooltip: context.strings.isArabic
                ? 'البحث في المنتجات'
                : 'Search products',
            constraints: const BoxConstraints.tightFor(width: 44, height: 44),
            padding: const EdgeInsets.all(8),
            onPressed: () => context.go('/catalog?focusSearch=1'),
            icon: const Icon(Icons.search, size: 20),
          ),
        if (!user.isGuest &&
            context.findAncestorWidgetOfExactType<SearchScreen>() == null)
          SizedBox(
            width: 44,
            child: IconButtonTheme(
              data: IconButtonThemeData(
                style: IconButton.styleFrom(
                  minimumSize: const Size(44, 44),
                  padding: const EdgeInsets.all(8),
                ),
              ),
              child: const SearchButton(),
            ),
          ),
        if (PermissionPolicy.route(
          user,
          '/notifications',
          companyId: ref.watch(selectedCompanyProvider),
        ))
          SizedBox(
            width: 44,
            child: IconButton(
              tooltip: context.strings.isArabic ? 'الإشعارات' : 'Notifications',
              iconSize: 21,
              padding: const EdgeInsets.all(8),
              onPressed: () => context.go('/notifications'),
              icon: const Icon(Icons.notifications_outlined),
            ),
          ),
        if (MediaQuery.sizeOf(context).width >= 900)
          const ConnectHeaderButton(),
      ],
    );
  }
}
