import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Coordinates the active form with shell navigation and Android back.
///
/// This guard only protects the current Flutter route. It does not prevent the
/// operating system from terminating the process.
class UnsavedChangesController extends ChangeNotifier {
  bool _isDirty = false;

  bool get isDirty => _isDirty;

  void markDirty() {
    if (_isDirty) return;
    _isDirty = true;
    notifyListeners();
  }

  void markClean() {
    if (!_isDirty) return;
    _isDirty = false;
    notifyListeners();
  }

  Future<bool> confirmIfNeeded(BuildContext context) async {
    if (!_isDirty || !context.mounted) return true;
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(isArabic ? 'تغييرات غير محفوظة' : 'Unsaved changes'),
        content: Text(
          isArabic
              ? 'لديك تغييرات لم تُحفظ. هل تريد مغادرة الشاشة؟'
              : 'You have changes that have not been saved. Leave this screen?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(isArabic ? 'البقاء' : 'Stay'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(isArabic ? 'مغادرة' : 'Leave'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Future<bool> runIfSafe(
    BuildContext context,
    VoidCallback navigation,
  ) async {
    if (!await confirmIfNeeded(context)) return false;
    navigation();
    return true;
  }
}

class UnsavedChangesHost extends StatefulWidget {
  const UnsavedChangesHost({required this.child, required this.onPop, super.key});

  final Widget child;
  final VoidCallback onPop;

  static UnsavedChangesCoordinator of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_UnsavedChangesScope>()!.coordinator;

  static UnsavedChangesCoordinator? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_UnsavedChangesScope>()?.coordinator;

  @override
  State<UnsavedChangesHost> createState() => _UnsavedChangesHostState();
}

bool _routerCanPop(BuildContext context) {
  try {
    return GoRouter.of(context).canPop();
  } catch (_) {
    return Navigator.maybeOf(context)?.canPop() ?? false;
  }
}

class _UnsavedChangesHostState extends State<UnsavedChangesHost> {
  final _coordinator = UnsavedChangesCoordinator();

  @override
  void dispose() {
    _coordinator.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _UnsavedChangesScope(
        coordinator: _coordinator,
        child: AnimatedBuilder(
          animation: _coordinator,
          child: widget.child,
          builder: (context, child) => PopScope<Object?>(
            canPop: _routerCanPop(context) && !_coordinator.isDirty,
            onPopInvokedWithResult: (didPop, result) async {
              if (didPop) return;
              if (await _coordinator.confirmIfNeeded(context) && mounted) {
                widget.onPop();
              }
            },
            child: child!,
          ),
        ),
      );
}

class UnsavedChangesCoordinator extends ChangeNotifier {
  UnsavedChangesController? _active;

  bool get isDirty => _active?.isDirty == true;

  void attach(UnsavedChangesController controller) {
    if (_active == controller) return;
    _active?.removeListener(notifyListeners);
    _active = controller;
    controller.addListener(notifyListeners);
    _notifyAfterBuild();
  }

  void detach(UnsavedChangesController controller) {
    if (_active != controller) return;
    controller.removeListener(notifyListeners);
    _active = null;
    _notifyAfterBuild();
  }

  bool _disposed = false;

  void _notifyAfterBuild() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_disposed) notifyListeners();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<bool> confirmIfNeeded(BuildContext context) =>
      _active?.confirmIfNeeded(context) ?? Future.value(true);

  Future<bool> runIfSafe(BuildContext context, VoidCallback navigation) async {
    if (!await confirmIfNeeded(context)) return false;
    navigation();
    return true;
  }
}

class UnsavedChangesScope extends StatefulWidget {
  const UnsavedChangesScope({required this.controller, required this.child, super.key});

  final UnsavedChangesController controller;
  final Widget child;

  @override
  State<UnsavedChangesScope> createState() => _UnsavedChangesScopeState();
}

class _UnsavedChangesScopeState extends State<UnsavedChangesScope> {
  UnsavedChangesCoordinator? _coordinator;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final coordinator = UnsavedChangesHost.maybeOf(context);
    if (_coordinator != coordinator) {
      _coordinator?.detach(widget.controller);
      _coordinator = coordinator;
      _coordinator?.attach(widget.controller);
    }
  }

  @override
  void didUpdateWidget(covariant UnsavedChangesScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _coordinator?.detach(oldWidget.controller);
      _coordinator?.attach(widget.controller);
    }
  }

  @override
  void dispose() {
    _coordinator?.detach(widget.controller);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _UnsavedChangesScope extends InheritedWidget {
  const _UnsavedChangesScope({
    required this.coordinator,
    required super.child,
  });

  final UnsavedChangesCoordinator coordinator;

  @override
  bool updateShouldNotify(_UnsavedChangesScope oldWidget) =>
      coordinator != oldWidget.coordinator;
}
