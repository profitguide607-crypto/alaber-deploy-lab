import 'dart:async';

import 'package:app/core/sync/sync_change_watch.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

// Scheduler, cancellation and transport hints only: no entities/DB/network.
void main() {
  testWidgets('one watcher and request despite repeated starts', (
    tester,
  ) async {
    final pending = Completer<bool>();
    var calls = 0, wakes = 0;
    final seen = <String>[];
    final watch = SyncChangeWatch(
      allowed: () => true,
      cursor: () => '12',
      waitForChange: (cursor, cancel) {
        calls++;
        seen.add(cursor);
        return pending.future;
      },
      synchronize: () async {
        wakes++;
      },
    );
    watch.start();
    watch.start();
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump(const Duration(seconds: 5));
    expect(calls, 1);
    expect(seen, ['12']);
    expect(wakes, 0);
    pending.complete(true);
    await tester.pump(const Duration(milliseconds: 1));
    expect(wakes, 1);
    watch.dispose();
    await tester.pump(const Duration(seconds: 40));
    expect(calls, 1);
  });

  testWidgets('offline gate stays silent and reconnect resumes automatically', (
    tester,
  ) async {
    var allowed = false, calls = 0;
    final pending = Completer<bool>();
    final watch = SyncChangeWatch(
      allowed: () => allowed,
      cursor: () => '0',
      waitForChange: (_, cancel) {
        calls++;
        return pending.future;
      },
      synchronize: () async {},
    );
    watch.start();
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump(const Duration(seconds: 3));
    expect(calls, 0);
    allowed = true;
    await tester.pump(const Duration(seconds: 1));
    expect(calls, 1);
    watch.dispose();
    pending.complete(false);
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets(
    'maintenance cancels in-flight response even after policy resumes',
    (tester) async {
      var allowed = true, wakes = 0;
      CancelToken? token;
      final pending = Completer<bool>();
      final watch = SyncChangeWatch(
        allowed: () => allowed,
        cursor: () => '5',
        waitForChange: (_, cancel) {
          token = cancel;
          return pending.future;
        },
        synchronize: () async {
          wakes++;
        },
      );
      watch.start();
      await tester.pump(const Duration(milliseconds: 1));
      allowed = false;
      await tester.pump(const Duration(milliseconds: 250));
      expect(token!.isCancelled, isTrue);
      allowed = true;
      pending.complete(true);
      await tester.pump(const Duration(milliseconds: 1));
      expect(wakes, 0);
      watch.dispose();
    },
  );

  testWidgets('disposing a live request never invokes synchronization', (
    tester,
  ) async {
    final pending = Completer<bool>();
    var wakes = 0;
    CancelToken? token;
    final watch = SyncChangeWatch(
      allowed: () => true,
      cursor: () => '0',
      waitForChange: (_, cancel) {
        token = cancel;
        return pending.future;
      },
      synchronize: () async {
        wakes++;
      },
    );
    watch.start();
    await tester.pump(const Duration(milliseconds: 1));
    watch.dispose();
    expect(token!.isCancelled, isTrue);
    pending.complete(true);
    await tester.pump(const Duration(milliseconds: 1));
    expect(wakes, 0);
    expect(watch.status, 'disposed');
  });

  testWidgets('connection failure uses bounded retry instead of busy-looping', (
    tester,
  ) async {
    var calls = 0;
    final pending = Completer<bool>();
    final watch = SyncChangeWatch(
      allowed: () => true,
      cursor: () => '0',
      waitForChange: (_, cancel) {
        calls++;
        if (calls == 1) throw StateError('offline');
        return pending.future;
      },
      synchronize: () async {},
    );
    watch.start();
    await tester.pump(const Duration(milliseconds: 1));
    expect(watch.status, 'reconnecting');
    expect(calls, 1);
    await tester.pump(const Duration(milliseconds: 1998));
    expect(calls, 1);
    await tester.pump(const Duration(milliseconds: 1));
    expect(calls, 2);
    watch.dispose();
    pending.complete(false);
    await tester.pump(const Duration(milliseconds: 1));
  });

  for (final code in [401, 403, 404, 405]) {
    testWidgets('HTTP $code preserves periodic fallback without retry storm', (
      tester,
    ) async {
      var calls = 0;
      final watch = SyncChangeWatch(
        allowed: () => true,
        cursor: () => '0',
        waitForChange: (_, cancel) async {
          calls++;
          final request = RequestOptions(path: '/sync/wait');
          throw DioException(
            requestOptions: request,
            response: Response(requestOptions: request, statusCode: code),
          );
        },
        synchronize: () async => fail('No pull for a rejected hint'),
      );
      watch.start();
      await tester.pump(const Duration(milliseconds: 1));
      expect(watch.status, 'periodic_fallback');
      await tester.pump(const Duration(minutes: 2));
      expect(calls, 1);
      watch.dispose();
    });
  }

  testWidgets('retained hint is paced while the existing engine settles', (
    tester,
  ) async {
    var calls = 0, wakes = 0;
    final watch = SyncChangeWatch(
      allowed: () => true,
      cursor: () => '3',
      waitForChange: (_, cancel) async {
        calls++;
        return true;
      },
      synchronize: () async {
        wakes++;
      },
    );
    watch.start();
    await tester.pump(const Duration(milliseconds: 1));
    expect(calls, 1);
    expect(wakes, 1);
    await tester.pump(const Duration(milliseconds: 998));
    expect(calls, 1);
    await tester.pump(const Duration(milliseconds: 1));
    expect(calls, 2);
    expect(wakes, 2);
    watch.dispose();
  });
}
