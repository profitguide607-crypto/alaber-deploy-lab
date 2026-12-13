import 'dart:async';

import 'package:app/core/database/bounded_resource_open.dart';
import 'package:flutter_test/flutter_test.dart';

// Generic resource handles only. No database connection or financial writes.
void main() {
  test(
    'ready resource is returned once and is not disposed as abandoned',
    () async {
      var disposed = 0;
      final value = await boundedResourceOpen(
        open: () async => 7,
        disposeLate: (_) => disposed++,
        timeout: const Duration(seconds: 1),
        timeoutError: () => StateError('timeout'),
        lateDisposeError: (_, _) {},
      );
      expect(value, 7);
      expect(disposed, 0);
    },
  );
  test(
    'timed out caller receives no late resource and disposal occurs once',
    () async {
      final opening = Completer<int>();
      final disposed = <int>[];
      final visible = boundedResourceOpen(
        open: () => opening.future,
        disposeLate: disposed.add,
        timeout: const Duration(milliseconds: 5),
        timeoutError: () => StateError('timeout'),
        lateDisposeError: (_, _) {},
      );
      await expectLater(visible, throwsStateError);
      expect(disposed, isEmpty);
      opening.complete(42);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(disposed, [42]);
    },
  );
  test('original opening failure propagates without a fake resource', () async {
    final visible = boundedResourceOpen<int>(
      open: () => Future.error(StateError('original')),
      disposeLate: (_) => fail('No resource exists'),
      timeout: const Duration(seconds: 1),
      timeoutError: () => StateError('timeout'),
      lateDisposeError: (_, _) {},
    );
    await expectLater(
      visible,
      throwsA(
        isA<StateError>().having((e) => e.message, 'message', 'original'),
      ),
    );
  });
  test(
    'late opening error is observed without completing failed caller twice',
    () async {
      final opening = Completer<int>();
      final visible = boundedResourceOpen(
        open: () => opening.future,
        disposeLate: (_) => fail('No late resource exists'),
        timeout: const Duration(milliseconds: 5),
        timeoutError: () => StateError('timeout'),
        lateDisposeError: (_, _) {},
      );
      await expectLater(visible, throwsStateError);
      opening.completeError(StateError('late failure'));
      await Future<void>.delayed(const Duration(milliseconds: 10));
    },
  );
  test(
    'failed late cleanup is reported to the caller fail-closed barrier',
    () async {
      final opening = Completer<int>();
      var failures = 0;
      final visible = boundedResourceOpen(
        open: () => opening.future,
        disposeLate: (_) => throw StateError('cleanup'),
        timeout: const Duration(milliseconds: 5),
        timeoutError: () => StateError('timeout'),
        lateDisposeError: (_, _) {
          failures++;
        },
      );
      await expectLater(visible, throwsStateError);
      opening.complete(1);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(failures, 1);
    },
  );
}
