import 'package:app/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('royal theme applies navy surfaces and metallic navigation accents', () {
    final theme = AppTheme.light;

    expect(theme.appBarTheme.backgroundColor, AberPalette.navy);
    expect(theme.appBarTheme.foregroundColor, Colors.white);
    expect(theme.scaffoldBackgroundColor, AberPalette.canvas);
    expect(theme.navigationBarTheme.backgroundColor, AberPalette.navy);
    expect(theme.navigationRailTheme.backgroundColor, AberPalette.navy);
    expect(
      theme.navigationBarTheme.labelTextStyle!.resolve(const {
        WidgetState.selected,
      })!.color,
      AberPalette.gold,
    );
    expect(
      theme.navigationRailTheme.unselectedIconTheme?.color,
      AberPalette.silver,
    );
  });

  test('dark theme uses a dark surface with high-contrast readable text', () {
    final theme = AppTheme.dark;
    expect(theme.brightness, Brightness.dark);
    expect(theme.colorScheme.surface.computeLuminance(), lessThan(0.1));
    expect(theme.colorScheme.onSurface, const Color(0xFFF7F8FF));
    expect(theme.textTheme.bodyMedium?.color, const Color(0xFFF7F8FF));
    expect(theme.inputDecorationTheme.hintStyle?.color, isNotNull);
  });
}
