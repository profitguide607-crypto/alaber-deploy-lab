import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum SessionStartupStep {
  idle,
  networkSettings,
  workspace,
  localIdentity,
  restoringSession,
  verifyingCredentials,
  ready,
  failed,
}

/// In-memory diagnostic stages only. No identifiers, credentials, tokens, URLs
/// or financial data are stored. This never authenticates or unlocks a workspace.
class SessionStartupProgress extends ChangeNotifier {
  int _generation = 0;
  bool _disposed = false;
  SessionStartupStep _step = SessionStartupStep.idle;
  DateTime? _started;
  SessionStartupStep get step => _step;
  DateTime? get startedAt => _started;

  int begin(SessionStartupStep step) {
    if (_disposed) return -1;
    final generation = ++_generation;
    _started = DateTime.now().toUtc();
    mark(generation, step);
    return generation;
  }

  void mark(int generation, SessionStartupStep step) {
    if (_disposed || generation != _generation) return;
    _step = step;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

final sessionStartupProgressProvider = Provider<SessionStartupProgress>((ref) {
  final progress = SessionStartupProgress();
  ref.onDispose(progress.dispose);
  return progress;
});
