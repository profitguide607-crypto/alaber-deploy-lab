import 'dart:async';

import 'package:app/core/local_offline/local_first_contract.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const contract = LocalFirstContract();
  final now = DateTime.utc(2026, 10, 25, 10);

  test('returns scoped local projection immediately and marks stale/pending state', () async {
    final refreshCompleter = Completer<LocalReadSnapshot<String>>();
    var refreshStarted = false;

    final result = await contract.read<String>(
      readLocal: () async => LocalReadSnapshot<String>(
        value: 'company-a-cached',
        fetchedAt: now.subtract(const Duration(hours: 3)),
        staleAfter: const Duration(hours: 1),
        hasPendingWrites: true,
      ),
      refresh: () {
        refreshStarted = true;
        return refreshCompleter.future;
      },
      networkAllowed: true,
      now: now,
    );

    expect(result.source, LocalReadSource.local);
    expect(result.value, 'company-a-cached');
    expect(result.freshness, LocalDataFreshness.stale);
    expect(result.hasPendingWrites, isTrue);
    expect(result.isRefreshing, isTrue);
    await Future<void>.delayed(Duration.zero);
    expect(refreshStarted, isTrue);
    refreshCompleter.complete(
      LocalReadSnapshot<String>(value: 'company-a-refreshed'),
    );
  });

  test('does not attempt network when offline and local projection is missing', () async {
    var refreshStarted = false;
    final result = await contract.read<String>(
      readLocal: () async => null,
      refresh: () async {
        refreshStarted = true;
        return const LocalReadSnapshot<String>(value: 'remote');
      },
      networkAllowed: false,
      now: now,
    );

    expect(result.source, LocalReadSource.unavailable);
    expect(result.isAvailable, isFalse);
    expect(result.value, isNull);
    expect(refreshStarted, isFalse);
  });

  test('serves local projection in offline mode without starting refresh', () async {
    var refreshStarted = false;
    final result = await contract.read<String>(
      readLocal: () async => LocalReadSnapshot<String>(
        value: 'cached-offline',
        fetchedAt: now,
        staleAfter: const Duration(days: 1),
      ),
      refresh: () async {
        refreshStarted = true;
        return const LocalReadSnapshot<String>(value: 'remote');
      },
      networkAllowed: false,
      now: now,
    );

    expect(result.source, LocalReadSource.local);
    expect(result.value, 'cached-offline');
    expect(result.isRefreshing, isFalse);
    expect(refreshStarted, isFalse);
  });

  test('fetches remote only when no local projection exists and network is allowed', () async {
    var refreshCount = 0;
    final result = await contract.read<String>(
      readLocal: () async => null,
      refresh: () async {
        refreshCount += 1;
        return LocalReadSnapshot<String>(
          value: 'company-b-remote',
          fetchedAt: now,
          staleAfter: const Duration(hours: 1),
        );
      },
      networkAllowed: true,
      now: now,
    );

    expect(refreshCount, 1);
    expect(result.source, LocalReadSource.remote);
    expect(result.value, 'company-b-remote');
    expect(result.freshness, LocalDataFreshness.current);
    expect(result.isRefreshing, isFalse);
  });

  test('local result remains usable when best-effort refresh fails', () async {
    final result = await contract.read<String>(
      readLocal: () async => LocalReadSnapshot<String>(
        value: 'cached',
        fetchedAt: now,
        staleAfter: const Duration(hours: 1),
      ),
      refresh: () async => throw StateError('network unavailable'),
      networkAllowed: true,
      now: now,
    );

    expect(result.value, 'cached');
    expect(result.source, LocalReadSource.local);
    await Future<void>.delayed(Duration.zero);
  });

  test('unknown timestamps do not imply fresh data', () async {
    final result = await contract.read<String>(
      readLocal: () async => const LocalReadSnapshot<String>(value: 'legacy'),
      refresh: () async => const LocalReadSnapshot<String>(value: 'remote'),
      networkAllowed: false,
      now: now,
    );

    expect(result.freshness, LocalDataFreshness.unknown);
  });
}
