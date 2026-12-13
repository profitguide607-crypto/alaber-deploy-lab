import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/assistant_appearance.dart';
import '../domain/assistant_intent.dart';
import '../infrastructure/assistant_appearance_store.dart';
import 'assistant_glyph.dart';
import 'package:app/core/widgets/status_snack.dart';

/// Shared by local and connected assistant paths; it never opens a second
/// engine or changes a service's permission/feature gate.
class AssistantFloatingOverlay extends ConsumerWidget {
  const AssistantFloatingOverlay({
    required this.child,
    required this.avatar,
    required this.onOpen,
    required this.tooltip,
    super.key,
  });
  final Widget child, avatar;
  final VoidCallback onOpen;
  final String tooltip;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appearance = ref.watch(assistantAppearanceProvider);
    final scope = ref.watch(assistantAppearanceScopeProvider);
    if (scope == null) return child;
    return AssistantFloatingDock(
      key: ObjectKey(scope),
      appearance: appearance,
      persona: appearance.persona,
      onSave: (next) {
        if (!identical(ref.read(assistantAppearanceProvider), appearance)) {
          return false;
        }
        return ref
            .read(assistantAppearanceProvider.notifier)
            .saveFor(scope, next);
      },
      avatar: avatar,
      onOpen: onOpen,
      tooltip: tooltip,
      child: child,
    );
  }
}

/// Positions are fractions of this safe rectangle, not absolute pixels.
/// Header, navigation/checkout bands, keyboard, cutouts and wide-screen rail
/// are reserved. If no 48px target fits, keep only the existing header entry.
Rect assistantDockBounds(
  Size size,
  MediaQueryData media,
  double extent,
  TextDirection direction,
) {
  final rail = size.width >= 1200
      ? 272.0
      : size.width >= 600
      ? 112.0
      : 0.0;
  final left =
      math.max(8.0, media.viewPadding.left) +
      (direction == TextDirection.ltr ? rail : 0);
  final right =
      size.width -
      math.max(8.0, media.viewPadding.right) -
      extent -
      (direction == TextDirection.rtl ? rail : 0);
  final top = math.max(8.0, media.viewPadding.top) + 64;
  final bottom =
      size.height -
      math.max(media.viewPadding.bottom + 128, media.viewInsets.bottom + 16) -
      extent;
  return Rect.fromLTRB(left, top, right, bottom);
}

class AssistantFloatingDock extends StatefulWidget {
  const AssistantFloatingDock({
    required this.child,
    required this.avatar,
    required this.onOpen,
    required this.tooltip,
    required this.appearance,
    required this.onSave,
    this.persona,
    super.key,
  });
  final Widget child, avatar;
  final VoidCallback onOpen;
  final String tooltip;
  final AssistantAppearance appearance;
  final AssistantPersona? persona;
  final bool Function(AssistantAppearance) onSave;
  @override
  State<AssistantFloatingDock> createState() => _AssistantFloatingDockState();
}

class _AssistantFloatingDockState extends State<AssistantFloatingDock> {
  AssistantAppearance? _drag;
  Offset _travel = Offset.zero;
  bool _menuOpen = false;
  bool _hiddenForSession = false;
  bool _dimmed = false;
  bool _dragging = false;
  bool _hovered = false;
  bool _pressed = false;
  Timer? _idle;
  bool get ar => Localizations.localeOf(context).languageCode == 'ar';

  @override
  void initState() {
    super.initState();
    _restartIdle();
  }

  @override
  void dispose() {
    _idle?.cancel();
    super.dispose();
  }

  /// The button rests at reduced opacity so content behind it stays readable,
  /// and returns to full strength on any pointer or keyboard contact.
  void _restartIdle() {
    _idle?.cancel();
    _idle = Timer(const Duration(milliseconds: 2600), () {
      if (mounted && !_dragging && !_menuOpen) setState(() => _dimmed = true);
    });
  }

  void _wake() {
    if (_dimmed) setState(() => _dimmed = false);
    _restartIdle();
  }

  void save(AssistantAppearance value) {
    if (!mounted) return;
    final saved = widget.onSave(value);
    setState(() {
      _drag = null;
      _dragging = false;
    });
    if (!saved) {
      showAutoSnack(context, ar
                ? 'لم يُحفظ موضع المساعد. أعد المحاولة.'
                : 'Assistant position was not saved. Try again.',);
    }
  }

  Future<void> menu() async {
    if (_menuOpen) return;
    _menuOpen = true;
    _idle?.cancel();
    final old = widget.appearance;
    final choice = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      builder: (dialog) => Wrap(
        children: [
          for (final item in <(String, IconData, String)>[
            (
              'size',
              Icons.photo_size_select_small,
              ar
                  ? (old.minimized ? 'تكبير المساعد' : 'تصغير المساعد')
                  : (old.minimized ? 'Expand assistant' : 'Minimize assistant'),
            ),
            ('left', Icons.arrow_back, ar ? 'نقل إلى اليسار' : 'Move left'),
            (
              'right',
              Icons.arrow_forward,
              ar ? 'نقل إلى اليمين' : 'Move right',
            ),
            ('up', Icons.arrow_upward, ar ? 'نقل إلى الأعلى' : 'Move up'),
            ('down', Icons.arrow_downward, ar ? 'نقل إلى الأسفل' : 'Move down'),
            (
              'reset',
              Icons.restart_alt,
              ar ? 'إعادة الموضع الافتراضي' : 'Reset position',
            ),
            (
              'hide',
              Icons.visibility_off_outlined,
              ar
                  ? 'إخفاء الأيقونة حتى إعادة التشغيل'
                  : 'Hide the icon until restart',
            ),
          ])
            ListTile(
              key: ValueKey('assistant-dock-${item.$1}'),
              leading: Icon(item.$2),
              title: Text(item.$3),
              onTap: () => Navigator.pop(dialog, item.$1),
            ),
        ],
      ),
    );
    _menuOpen = false;
    if (!mounted || choice == null) {
      _restartIdle();
      return;
    }
    if (choice == 'hide') {
      setState(() => _hiddenForSession = true);
      return;
    }
    save(switch (choice) {
      'size' => old.copyWith(minimized: !old.minimized),
      'left' => old.copyWith(x: 0),
      'right' => old.copyWith(x: 1),
      'up' => old.copyWith(y: (old.y - .25).clamp(0, 1)),
      'down' => old.copyWith(y: (old.y + .25).clamp(0, 1)),
      _ => old.copyWith(x: 1, y: 1, minimized: false),
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_hiddenForSession) return widget.child;
    return LayoutBuilder(
      builder: (context, constraints) {
        final appearance = _drag ?? widget.appearance;
        final extent = appearance.minimized ? 48.0 : 56.0;
        final bounds = assistantDockBounds(
          constraints.biggest,
          MediaQuery.of(context),
          extent,
          Directionality.of(context),
        );
        if (!constraints.hasBoundedWidth ||
            !constraints.hasBoundedHeight ||
            bounds.width <= 0 ||
            bounds.height <= 0) {
          return widget.child;
        }
        final offset = Offset(
          bounds.left + bounds.width * appearance.x,
          bounds.top + bounds.height * appearance.y,
        );
        final persona = widget.persona ?? appearance.persona;
        return Stack(
          fit: StackFit.expand,
          children: [
            widget.child,
            Positioned(
              left: offset.dx,
              top: offset.dy,
              width: extent,
              height: extent,
              child: Semantics(
                label: widget.tooltip,
                hint: ar
                    ? 'انقر للفتح، اسحب لأي اتجاه لنقله، أو اضغط مطولاً للخيارات'
                    : 'Tap to open, drag in any direction to move, or long press for options',
                customSemanticsActions: {
                  CustomSemanticsAction(
                    label: ar ? 'خيارات المساعد' : 'Assistant options',
                  ): menu,
                },
                child: MouseRegion(
                  onEnter: (_) {
                    _wake();
                    setState(() => _hovered = true);
                  },
                  onHover: (_) => _wake(),
                  onExit: (_) {
                    if (_hovered) setState(() => _hovered = false);
                  },
                  child: AnimatedScale(
                    scale: _dragging
                        ? 1.07
                        : _pressed
                        ? .94
                        : _hovered
                        ? 1.04
                        : 1,
                    duration: const Duration(milliseconds: 140),
                    child: AnimatedOpacity(
                      opacity: _dimmed ? .62 : 1,
                      duration: const Duration(milliseconds: 260),
                      child: GestureDetector(
                        key: const Key('assistant-floating-hit-target'),
                        dragStartBehavior: DragStartBehavior.down,
                        onTapDown: (_) => setState(() => _pressed = true),
                        onTapUp: (_) {
                          if (_pressed) setState(() => _pressed = false);
                        },
                        onTapCancel: () {
                          if (_pressed) setState(() => _pressed = false);
                        },
                        onLongPress: menu,
                        onPanStart: (_) {
                          _idle?.cancel();
                          HapticFeedback.selectionClick();
                          setState(() {
                            _dragging = true;
                            _dimmed = false;
                            _travel = Offset.zero;
                            _drag = widget.appearance;
                          });
                        },
                        onPanUpdate: (details) {
                          final next = _drag ?? appearance;
                          _travel += details.delta;
                          setState(
                            () => _drag = next.copyWith(
                              x: (next.x + details.delta.dx / bounds.width)
                                  .clamp(0, 1),
                              y: (next.y + details.delta.dy / bounds.height)
                                  .clamp(0, 1),
                            ),
                          );
                        },
                        onPanEnd: (_) {
                          final next = _drag;
                          if (next == null) {
                            _restartIdle();
                            return;
                          }
                          // Any direction is kept exactly as the user left it:
                          // a free position is the point of the control, not a
                          // forced corner after sign-in.
                          if (_travel.distance < 4) {
                            setState(() => _drag = null);
                            _restartIdle();
                            return;
                          }
                          HapticFeedback.selectionClick();
                          save(next);
                          _restartIdle();
                        },
                        onPanCancel: () {
                          setState(() => _drag = null);
                          _restartIdle();
                        },
                        child: FloatingActionButton(
                          heroTag: 'alaber-assistant-single-entry',
                          elevation: _dragging ? 8 : 4,
                          backgroundColor: Theme.of(context)
                              .colorScheme
                              .primary,
                          onPressed: () {
                            _wake();
                            widget.onOpen();
                          },
                          child: AssistantMark(
                            persona: persona,
                            size: appearance.minimized ? 30 : 34,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
