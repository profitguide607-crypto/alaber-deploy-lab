import 'package:flutter/material.dart';

import '../../core/localization/app_strings.dart';
import '../../core/routing/responsive_shell.dart';

enum StoreProductDensity { compact, standard, large }

abstract final class StoreGridLayout {
  static int columns(
    double width, {
    StoreProductDensity density = StoreProductDensity.standard,
  }) {
    if (density == StoreProductDensity.compact) {
      return width < 360
          ? 2
          : width < 640
          ? 3
          : width < 900
          ? 4
          : width < 1300
          ? 5
          : 6;
    }
    if (density == StoreProductDensity.large) {
      return width < 720
          ? 1
          : width < 1060
          ? 2
          : width < 1400
          ? 3
          : 4;
    }
    return width < 360
        ? 1
        : width < 720
        ? 2
        : width < 1060
        ? 3
        : width < 1400
        ? 4
        : 5;
  }

  static double pagePadding(double width, double tokenPadding) {
    if (width >= 1440) return 40;
    if (width >= AberBreakpoints.desktop) return 28;
    if (width >= AberBreakpoints.tablet) return 20;
    return tokenPadding.clamp(12, 20).toDouble();
  }

  static double extent(
    double width,
    double textScale, {
    StoreProductDensity density = StoreProductDensity.standard,
  }) {
    final count = columns(width, density: density);
    final tile = (width - (count - 1) * 14) / count;
    final imageFactor = switch (density) {
      StoreProductDensity.compact => .62,
      StoreProductDensity.standard => .75,
      StoreProductDensity.large => .92,
    };
    final contentHeight = switch (density) {
      StoreProductDensity.compact => 184.0,
      StoreProductDensity.standard => 224.0,
      StoreProductDensity.large => 244.0,
    };
    return tile * imageFactor +
        contentHeight * (textScale < 1 ? 1 : textScale);
  }
}

class StoreProductDensityControl extends StatelessWidget {
  const StoreProductDensityControl({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final StoreProductDensity value;
  final ValueChanged<StoreProductDensity> onChanged;

  @override
  Widget build(BuildContext context) {
    final labels = context.strings.isArabic
        ? const ['صغيرة', 'متوسطة', 'كبيرة']
        : const ['Small', 'Medium', 'Large'];
    return SegmentedButton<StoreProductDensity>(
      showSelectedIcon: false,
      style: const ButtonStyle(
        visualDensity: VisualDensity.compact,
        padding: WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        ),
      ),
      segments: [
        ButtonSegment(
          value: StoreProductDensity.compact,
          icon: const Icon(Icons.grid_view, size: 18),
          tooltip: labels[0],
        ),
        ButtonSegment(
          value: StoreProductDensity.standard,
          icon: const Icon(Icons.apps, size: 18),
          tooltip: labels[1],
        ),
        ButtonSegment(
          value: StoreProductDensity.large,
          icon: const Icon(Icons.view_agenda_outlined, size: 18),
          tooltip: labels[2],
        ),
      ],
      selected: {value},
      onSelectionChanged: (selection) {
        if (selection.isNotEmpty) onChanged(selection.first);
      },
    );
  }
}
