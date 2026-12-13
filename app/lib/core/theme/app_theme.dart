import 'package:flutter/material.dart';

import '../widgets/status_snack.dart';

part 'theme_controls.dart';

abstract final class AberPalette {
  static const navy = Color(0xFF16466B);
  static const gold = Color(0xFFD4AF37);
  static const silver = Color(0xFFC0C0C0);
  static const canvas = Color(0xFFF7F7F5);
  static const ink = Color(0xFF171A24);
  static const muted = Color(0xFF626773);
  static const error = Color(0xFFB3261E);
  static const success = Color(0xFF236B4A);
}

@immutable
class AberTokens extends ThemeExtension<AberTokens> {
  const AberTokens({this.pagePadding = 20, this.cardRadius = 18});
  final double pagePadding;
  final double cardRadius;

  @override
  AberTokens copyWith({double? pagePadding, double? cardRadius}) => AberTokens(
    pagePadding: pagePadding ?? this.pagePadding,
    cardRadius: cardRadius ?? this.cardRadius,
  );

  @override
  AberTokens lerp(ThemeExtension<AberTokens>? other, double t) =>
      other is! AberTokens
      ? this
      : AberTokens(
          pagePadding: pagePadding + (other.pagePadding - pagePadding) * t,
          cardRadius: cardRadius + (other.cardRadius - cardRadius) * t,
        );
}

abstract final class AppTheme {
  static TextTheme _readableText(ColorScheme colors) => TextTheme(
    headlineMedium: TextStyle(
      fontFamily: 'Cairo',
      fontFamilyFallback: const ['NotoSansArabic', 'NotoSans'],
      fontSize: 26,
      height: 1.4,
      fontWeight: FontWeight.w600,
      color: colors.onSurface,
    ),
    titleLarge: TextStyle(
      fontFamily: 'Cairo',
      fontFamilyFallback: const ['NotoSansArabic', 'NotoSans'],
      fontSize: 22,
      height: 1.4,
      fontWeight: FontWeight.w600,
      color: colors.onSurface,
    ),
    titleMedium: TextStyle(
      fontSize: 18,
      height: 1.5,
      fontWeight: FontWeight.w600,
      color: colors.onSurface,
    ),
    titleSmall: TextStyle(
      fontSize: 16,
      height: 1.5,
      fontWeight: FontWeight.w600,
      color: colors.onSurface,
    ),
    bodyLarge: TextStyle(fontSize: 16, height: 1.6, color: colors.onSurface),
    bodyMedium: TextStyle(fontSize: 15, height: 1.6, color: colors.onSurface),
    bodySmall: TextStyle(
      fontSize: 13,
      height: 1.5,
      color: colors.onSurfaceVariant,
    ),
    labelLarge: TextStyle(
      fontSize: 15,
      height: 1.4,
      fontWeight: FontWeight.w600,
      color: colors.onSurface,
    ),
    labelMedium: TextStyle(fontSize: 14, height: 1.4, color: colors.onSurface),
    labelSmall: TextStyle(
      fontSize: 13,
      height: 1.4,
      color: colors.onSurfaceVariant,
    ),
  );
  static ThemeData get light {
    final scheme = ColorScheme.fromSeed(
      seedColor: AberPalette.navy,
      primary: AberPalette.navy,
      secondary: AberPalette.gold,
      surface: Colors.white,
      error: AberPalette.error,
    );
    return polishTheme(
      ThemeData(
        useMaterial3: true,
        colorScheme: scheme,
        fontFamily: 'NotoSansArabic',
        fontFamilyFallback: const ['NotoSans'],
        materialTapTargetSize: MaterialTapTargetSize.padded,
        iconButtonTheme: IconButtonThemeData(
          style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
        ),
        scaffoldBackgroundColor: AberPalette.canvas,
        // R172: مستوى واحد لكل الشاشات — نمط الشريط السفلي الموحد.
        snackBarTheme: aberSnackBarTheme(Brightness.light),
        textTheme: _readableText(scheme),
        extensions: const [AberTokens()],
        appBarTheme: const AppBarTheme(
          backgroundColor: AberPalette.navy,
          foregroundColor: Colors.white,
          centerTitle: false,
        ),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: AberPalette.navy,
          indicatorColor: AberPalette.gold,
          iconTheme: WidgetStateProperty.resolveWith(
            (states) => IconThemeData(
              color: states.contains(WidgetState.selected)
                  ? AberPalette.navy
                  : AberPalette.silver,
            ),
          ),
          labelTextStyle: WidgetStatePropertyAll(
            TextStyle(color: AberPalette.gold),
          ),
        ),
        navigationRailTheme: const NavigationRailThemeData(
          backgroundColor: AberPalette.navy,
          selectedIconTheme: IconThemeData(color: AberPalette.gold),
          unselectedIconTheme: IconThemeData(color: AberPalette.silver),
          selectedLabelTextStyle: TextStyle(color: AberPalette.gold),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 16,
          ),
          labelStyle: const TextStyle(color: AberPalette.muted, fontSize: 15),
          hintStyle: const TextStyle(color: AberPalette.muted, fontSize: 15),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AberPalette.navy, width: 2),
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AberPalette.silver),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AberPalette.silver),
          ),
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: AberPalette.navy,
            foregroundColor: Colors.white,
            minimumSize: const Size(48, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      ),
    );
  }

  static ThemeData get dark {
    final scheme = ColorScheme.fromSeed(
      seedColor: AberPalette.gold,
      brightness: Brightness.dark,
      primary: const Color(0xFFFFD866),
      onPrimary: AberPalette.navy,
      secondary: const Color(0xFFE7C45A),
      onSecondary: AberPalette.navy,
      surface: const Color(0xFF151A2D),
      onSurface: const Color(0xFFF7F8FF),
      surfaceContainerHighest: const Color(0xFF292F45),
      onSurfaceVariant: const Color(0xFFD7DCEF),
      error: const Color(0xFFFFB4AB),
      onError: const Color(0xFF690005),
    );
    return polishTheme(
      ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: scheme,
        fontFamily: 'NotoSansArabic',
        fontFamilyFallback: const ['NotoSans'],
        materialTapTargetSize: MaterialTapTargetSize.padded,
        iconButtonTheme: IconButtonThemeData(
          style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
        ),
        scaffoldBackgroundColor: const Color(0xFF0D1222),
        snackBarTheme: aberSnackBarTheme(Brightness.dark),
        extensions: const [AberTokens()],
        textTheme: _readableText(scheme),
        appBarTheme: const AppBarTheme(
          backgroundColor: AberPalette.navy,
          foregroundColor: Color(0xFFFFD866),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFF1B2136),
          labelStyle: const TextStyle(color: Color(0xFFD7DCEF)),
          hintStyle: const TextStyle(color: Color(0xFFB9C0D6)),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(14)),
            borderSide: BorderSide(color: Color(0xFF66708D)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(14)),
            borderSide: BorderSide(color: Color(0xFF66708D)),
          ),
        ),
        cardTheme: CardThemeData(
          color: const Color(0xFF151A2D),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(18)),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFFFD866),
            foregroundColor: AberPalette.navy,
            minimumSize: const Size(48, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      ),
    );
  }
}
