import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../localization/app_strings.dart';
import '../sync/sync_providers.dart';
import '../theme/app_theme.dart';

class AberBreakpoints {
  static const tablet = 600.0;
  static const desktop = 1024.0;
  static int columns(double width) => width < tablet
      ? 1
      : width < desktop
      ? 2
      : 4;
}

class ResponsiveShell extends ConsumerWidget {
  const ResponsiveShell({
    required this.selectedIndex,
    required this.onSelect,
    required this.child,
    this.goldIdleLabels = false,
    this.visibleDestinationIndexes = const [0, 1, 2, 3],
    super.key,
  });
  final bool goldIdleLabels;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final Widget child;

  /// Canonical indices: catalog, categories, orders, cart, account.
  final List<int> visibleDestinationIndexes;

  @override
  Widget build(BuildContext context, WidgetRef ref) => LayoutBuilder(
    builder: (context, constraints) {
      final s = context.strings;
      ref.watch(
        syncRuntimeProvider,
      ); // Preserve existing runtime owner, without the old status row.
      final content = child;
      final allDestinations = <NavigationDestination>[
        NavigationDestination(
          icon: const Icon(Icons.storefront_outlined),
          selectedIcon: const Icon(Icons.storefront),
          label: s.home,
        ),
        NavigationDestination(
          icon: const Icon(Icons.category_outlined),
          label: s.categories,
        ),
        NavigationDestination(
          icon: const Icon(Icons.receipt_long_outlined),
          label: s.orders,
        ),
        NavigationDestination(
          icon: const Icon(Icons.shopping_bag_outlined),
          label: s.cart,
        ),
        NavigationDestination(
          icon: const Icon(Icons.person_outline),
          label: s.account,
        ),
      ];
      final visibleIndexes = visibleDestinationIndexes
          .where((index) => index >= 0 && index < allDestinations.length)
          .toList();
      final destinations = visibleIndexes
          .map((index) => allDestinations[index])
          .toList();
      final selectedVisibleIndex = visibleIndexes.indexOf(selectedIndex);
      final safeSelectedIndex = selectedVisibleIndex < 0
          ? 0
          : selectedVisibleIndex;
      void selectVisible(int index) {
        if (index >= 0 && index < visibleIndexes.length) {
          onSelect(visibleIndexes[index]);
        }
      }

      if (constraints.maxWidth >= AberBreakpoints.desktop) {
        return Scaffold(
          body: Row(
            children: [
              NavigationRail(
                extended: constraints.maxWidth >= 1200,
                unselectedLabelTextStyle:
                    (goldIdleLabels ||
                        Theme.of(context).brightness == Brightness.light)
                    ? const TextStyle(color: AberPalette.gold)
                    : null,
                selectedIndex: safeSelectedIndex,
                onDestinationSelected: selectVisible,
                destinations: destinations
                    .map(
                      (d) => NavigationRailDestination(
                        icon: d.icon,
                        selectedIcon: d.selectedIcon,
                        label: Text(d.label),
                      ),
                    )
                    .toList(),
              ),
              const VerticalDivider(width: 1),
              Expanded(child: content),
            ],
          ),
        );
      }
      if (constraints.maxWidth >= AberBreakpoints.tablet) {
        return Scaffold(
          body: Row(
            children: [
              NavigationRail(
                labelType: NavigationRailLabelType.all,
                unselectedLabelTextStyle: goldIdleLabels
                    ? const TextStyle(color: AberPalette.gold)
                    : null,
                selectedIndex: safeSelectedIndex,
                onDestinationSelected: selectVisible,
                destinations: destinations
                    .map(
                      (d) => NavigationRailDestination(
                        icon: d.icon,
                        selectedIcon: d.selectedIcon,
                        label: Text(d.label),
                      ),
                    )
                    .toList(),
              ),
              const VerticalDivider(width: 1),
              Expanded(child: content),
            ],
          ),
        );
      }
      return Scaffold(
        body: content,
        bottomNavigationBar: NavigationBarTheme(
          data: NavigationBarTheme.of(context).copyWith(
            labelTextStyle: goldIdleLabels
                ? WidgetStateProperty.resolveWith((states) {
                    final style = NavigationBarTheme.of(context).labelTextStyle
                        ?.resolve(states);
                    return states.contains(WidgetState.selected)
                        ? style
                        : (style ?? const TextStyle()).copyWith(
                            color: AberPalette.gold,
                          );
                  })
                : NavigationBarTheme.of(context).labelTextStyle,
          ),
          child: NavigationBar(
            selectedIndex: safeSelectedIndex,
            onDestinationSelected: selectVisible,
            destinations: destinations,
          ),
        ),
      );
    },
  );
}
