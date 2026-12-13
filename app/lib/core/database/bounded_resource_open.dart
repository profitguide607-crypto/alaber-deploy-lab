import 'dart:async';

/// Bound caller waiting without pretending to cancel a platform open. A resource
/// arriving after abandonment is disposed, never returned to another caller.
/// The caller must keep its existing opening/close barriers for mutual exclusion.
Future<T> boundedResourceOpen<T>({
  required Future<T> Function() open,
  required FutureOr<void> Function(T) disposeLate,
  required Duration timeout,
  required Object Function() timeoutError,
  required void Function(Object, StackTrace) lateDisposeError,
}) {
  var abandoned = false;
  final visible = Completer<T>();
  final timer = Timer(timeout, () {
    abandoned = true;
    if (!visible.isCompleted) visible.completeError(timeoutError());
  });
  Future<T>.sync(open).then(
    (resource) async {
      timer.cancel();
      if (abandoned) {
        try {
          await disposeLate(resource);
        } catch (error, stack) {
          lateDisposeError(error, stack);
        }
      } else {
        visible.complete(resource);
      }
    },
    onError: (Object error, StackTrace stack) {
      timer.cancel();
      if (!abandoned && !visible.isCompleted) {
        visible.completeError(error, stack);
      }
    },
  );
  return visible.future;
}
