import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/localization/app_strings.dart';
import '../../core/routing/app_preferences.dart';

/// Compact secondary actions; assistant and search retain their own hit targets.
class StoreHeaderMenu extends ConsumerWidget {
  const StoreHeaderMenu({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.strings;
    return PopupMenuButton<String>(
      tooltip: s.isArabic ? 'خيارات المتجر' : 'Store options',
      onSelected: (value) {
        if (value == 'language') {
          ref.read(localeProvider.notifier).toggle();
        } else {
          context.go(value);
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(value: 'language', child: Text(s.switchLanguage)),
        PopupMenuItem(value: '/cart', child: Text(s.cart)),
        PopupMenuItem(value: '/favorites', child: Text(s.isArabic ? 'مفضلتي' : 'My favorites')),
        PopupMenuItem(value: '/account', child: Text(s.account)),
      ],
    );
  }
}
