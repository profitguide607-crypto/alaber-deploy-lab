import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'session_providers.dart';

/// Both account actions share one in-flight operation. No administrative
/// permissions or role changes are needed to end the current session.
class SignOutAction extends ChangeNotifier {
  SignOutAction(this._signOut);
  final Future<void> Function() _signOut;
  Future<void>? _inFlight;
  bool _busy = false;
  bool _disposed = false;
  bool get busy => _busy;

  Future<void> run() {
    if (_inFlight != null) return _inFlight!;
    final done = Completer<void>();
    _inFlight = done.future;
    _busy = true;
    notifyListeners();
    _perform().then(done.complete, onError: done.completeError);
    return done.future;
  }

  Future<void> _perform() async {
    try {
      await _signOut();
    } finally {
      _inFlight = null;
      _busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

final signOutActionProvider = Provider<SignOutAction>((ref) {
  final action = SignOutAction(
    () => ref.read(sessionProvider.notifier).signOut(),
  );
  ref.onDispose(action.dispose);
  return action;
});
