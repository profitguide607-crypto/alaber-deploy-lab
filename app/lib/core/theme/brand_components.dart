export 'responsive_form.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_theme.dart';

enum BrandAction { approve, reject, pending, neutral }

/// Meaning is carried by text and icon as well as color.
class BrandActionButton extends StatelessWidget {
  const BrandActionButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.action = BrandAction.neutral,
  });
  final String label;
  final VoidCallback? onPressed;
  final BrandAction action;
  @override
  Widget build(BuildContext context) {
    final (color, icon) = switch (action) {
      BrandAction.approve => (AberPalette.success, Icons.check_circle_outline),
      BrandAction.reject => (AberPalette.error, Icons.cancel_outlined),
      BrandAction.pending => (const Color(0xFF8A4B06), Icons.schedule_outlined),
      BrandAction.neutral => (AberPalette.navy, Icons.arrow_forward_outlined),
    };
    return FilledButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 26),
      label: Text(label),
      style: FilledButton.styleFrom(
        backgroundColor: color,
        foregroundColor: Colors.white,
        minimumSize: const Size(52, 52),
        textStyle: const TextStyle(
          fontFamily: 'NotoSansArabic',
          fontFamilyFallback: ['NotoSans'],
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class BrandSectionTitle extends StatelessWidget {
  const BrandSectionTitle(this.title, {super.key, this.icon});
  final String title;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    decoration: BoxDecoration(
      color: AberPalette.navy,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AberPalette.gold),
    ),
    child: Row(
      children: [
        if (icon != null) ...[
          Icon(icon, color: AberPalette.gold),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              height: 1.5,
              color: Theme.of(context).brightness == Brightness.dark
                  ? Colors.white
                  : AberPalette.gold,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Existing dialogs can reuse this instead of fixed, non-scrollable widths.
class ResponsiveDialogBody extends StatelessWidget {
  const ResponsiveDialogBody({
    super.key,
    required this.child,
    this.maxWidth = 980,
  });
  final Widget child;
  final double maxWidth;
  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return SizedBox(
      width: math.min(maxWidth, math.max(160, size.width - 48)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: math.max(
            120,
            (size.height - MediaQuery.viewInsetsOf(context).bottom - 190) * .95,
          ),
        ),
        child: SingleChildScrollView(
          primary: false,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: child,
        ),
      ),
    );
  }
}
