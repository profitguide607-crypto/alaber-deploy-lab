part of 'app_theme.dart';

/// One source of interaction geometry for light/dark and compact/large screens.
abstract final class BrandMetrics {
  static const touchTarget = 52.0;
  static const actionGap = 12.0;
  static const fieldGap = 16.0;
  static const radius = 16.0;
}

ThemeData polishTheme(ThemeData theme) {
  final dark = theme.brightness == Brightness.dark;
  final surface = theme.colorScheme.surface;
  final shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(BrandMetrics.radius),
  );
  final text = const TextStyle(
    fontFamily: 'NotoSansArabic',
    fontFamilyFallback: ['NotoSans'],
    fontSize: 16,
    fontWeight: FontWeight.w600,
    height: 1.4,
  );
  final base = ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(Size(52, 52)),
    padding: const WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: 20, vertical: 14),
    ),
    textStyle: WidgetStatePropertyAll(text),
    shape: WidgetStatePropertyAll(shape),
    tapTargetSize: MaterialTapTargetSize.padded,
    visualDensity: VisualDensity.standard,
  );
  return theme.copyWith(
    appBarTheme: theme.appBarTheme.copyWith(
      toolbarHeight: 52,
      titleTextStyle: TextStyle(
        fontFamily: 'Cairo',
        fontFamilyFallback: const ['NotoSansArabic', 'NotoSans'],
        fontSize: 20,
        height: 1.4,
        fontWeight: FontWeight.w700,
        color: dark ? Colors.white : AberPalette.gold,
      ),
      shape: const RoundedRectangleBorder(
        side: BorderSide(color: AberPalette.gold, width: 1),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(16)),
      ),
    ),
    navigationBarTheme: theme.navigationBarTheme.copyWith(
      backgroundColor: AberPalette.navy,
      indicatorColor: AberPalette.gold,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 26,
          color: states.contains(WidgetState.selected)
              ? AberPalette.navy
              : Colors.white,
        ),
      ),
      labelTextStyle: WidgetStatePropertyAll(
        TextStyle(
          fontFamily: 'NotoSansArabic',
          color: dark ? Colors.white : AberPalette.gold,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    navigationRailTheme: theme.navigationRailTheme.copyWith(
      backgroundColor: AberPalette.navy,
      selectedIconTheme: const IconThemeData(color: AberPalette.gold, size: 28),
      unselectedIconTheme: const IconThemeData(
        color: AberPalette.silver,
        size: 26,
      ),
      selectedLabelTextStyle: const TextStyle(
        color: AberPalette.gold,
        fontSize: 15,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        minimumSize: const Size(52, 52),
        iconSize: 26,
        padding: const EdgeInsets.all(12),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: base.merge(theme.filledButtonTheme.style),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(style: base),
    outlinedButtonTheme: OutlinedButtonThemeData(style: base),
    textButtonTheme: TextButtonThemeData(style: base),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(52, 52)),
        textStyle: WidgetStatePropertyAll(text),
        tapTargetSize: MaterialTapTargetSize.padded,
      ),
    ),
    chipTheme: theme.chipTheme.copyWith(
      labelStyle: theme.textTheme.labelLarge,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      shape: shape,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: surface,
      elevation: 6,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
    ),
    cardTheme: theme.cardTheme.copyWith(
      elevation: 1,
      margin: const EdgeInsets.symmetric(vertical: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: theme.colorScheme.outlineVariant.withValues(alpha: .5),
        ),
      ),
    ),
    inputDecorationTheme: theme.inputDecorationTheme.copyWith(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
    ),
  );
}
