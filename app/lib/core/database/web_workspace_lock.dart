import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'workspace_access_error.dart';

/// Cooperative, origin-scoped lock. Held for the page lifetime, not stolen or
/// queued, so a second tab cannot open its own stale IndexedDB memory mirror.
Completer<void>? _held;
Future<void>? _acquiring;

Future<void> acquireWebWorkspaceLock() => _acquiring ??= _acquire();

Future<void> _acquire() async {
  if (_held != null) return;
  if (!web.window.isSecureContext) {
    throw WorkspaceAccessError(WorkspaceAccessError.insecure);
  }
  final ready = Completer<void>();
  try {
    final request = web.window.navigator.locks.request(
      'alaber_read_cache:single-owner:v1',
      web.LockOptions(mode: 'exclusive', ifAvailable: true),
      ((web.Lock? lock) {
        if (lock == null) {
          ready.completeError(WorkspaceAccessError(WorkspaceAccessError.inUse));
          return Future<JSAny?>.value(null).toJS;
        }
        final held = _held = Completer<void>();
        ready.complete();
        return held.future.then<JSAny?>((_) => null).toJS;
      }).toJS,
    );
    unawaited(
      request.toDart.then<void>(
        (_) {},
        onError: (Object error, StackTrace stack) {
          if (!ready.isCompleted) {
            ready.completeError(
              WorkspaceAccessError(WorkspaceAccessError.unavailable),
              stack,
            );
          }
        },
      ),
    );
  } catch (_) {
    if (!ready.isCompleted) {
      ready.completeError(
        WorkspaceAccessError(WorkspaceAccessError.unavailable),
      );
    }
  }
  await ready.future;
}
