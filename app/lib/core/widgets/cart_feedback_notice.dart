import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../theme/app_theme.dart';

/// A single short, pointer-transparent notice owned by the originating route.
/// No global snackbar queue and no notification carried into the next screen.
abstract final class CartFeedbackNotice {
  static OverlayEntry? _entry;
  static Timer? _timer;
  static GoRouter? _router;
  static VoidCallback? _listener;

  static void dismiss() {
    _timer?.cancel();
    _timer = null;
    if (_listener != null) _router?.routerDelegate.removeListener(_listener!);
    _router = null;
    _listener = null;
    _entry?.remove();
    _entry?.dispose();
    _entry = null;
  }

  static void show(BuildContext context, String message) {
    dismiss();
    if (!context.mounted) return;
    final overlay = Overlay.maybeOf(context);
    final route = ModalRoute.of(context);
    if (overlay == null || route?.isCurrent == false) return;
    try {
      _router = GoRouter.of(context);
      final location = _router!.routeInformationProvider.value.uri;
      _listener = () {
        if (_router?.routeInformationProvider.value.uri != location) dismiss();
      };
      _router!.routerDelegate.addListener(_listener!);
    } catch (_) {
      /* A standalone editor may have no GoRouter ancestor. */
    }
    _entry = OverlayEntry(
      builder: (overlayContext) => Positioned(
        top: MediaQuery.paddingOf(overlayContext).top + kToolbarHeight + 8,
        left: 16,
        right: 16,
        child: IgnorePointer(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Semantics(
                liveRegion: true,
                child: Material(
                  key: const ValueKey('cart-top-notice'),
                  color: AberPalette.navy.withValues(alpha: .78),
                  borderRadius: BorderRadius.circular(14),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 9,
                    ),
                    child: Text(
                      message,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    overlay.insert(_entry!);
    var ticks = 0;
    _timer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (++ticks >= 12 || !context.mounted || route?.isCurrent == false) {
        dismiss();
      }
    });
  }
}
