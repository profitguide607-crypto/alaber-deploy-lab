import 'dart:async';

/// Identifies which source supplied a local-first read.
enum LocalReadSource { local, remote, unavailable }

/// Freshness is presentation metadata only; it must never grant authorization.
enum LocalDataFreshness { current, stale, unknown }

class LocalReadSnapshot<T> {
  const LocalReadSnapshot({
    required this.value,
    this.fetchedAt,
    this.staleAfter,
    this.hasPendingWrites = false,
  });

  final T value;
  final DateTime? fetchedAt;
  final Duration? staleAfter;
  final bool hasPendingWrites;

  LocalDataFreshness freshnessAt(DateTime now) {
    final fetched = fetchedAt;
    final ageLimit = staleAfter;
    if (fetched == null || ageLimit == null) return LocalDataFreshness.unknown;
    return now.toUtc().difference(fetched.toUtc()) > ageLimit
        ? LocalDataFreshness.stale
        : LocalDataFreshness.current;
  }
}

class LocalFirstResult<T> {
  const LocalFirstResult._({
    required this.source,
    this.snapshot,
    this.freshness = LocalDataFreshness.unknown,
    this.isRefreshing = false,
  });

  factory LocalFirstResult.fromLocal(
    LocalReadSnapshot<T> snapshot, {
    required DateTime now,
    required bool isRefreshing,
  }) => LocalFirstResult<T>._(
    source: LocalReadSource.local,
    snapshot: snapshot,
    freshness: snapshot.freshnessAt(now),
    isRefreshing: isRefreshing,
  );

  factory LocalFirstResult.fromRemote(
    LocalReadSnapshot<T> snapshot, {
    required DateTime now,
  }) => LocalFirstResult<T>._(
        source: LocalReadSource.remote,
        snapshot: snapshot,
        freshness: snapshot.freshnessAt(now),
      );

  factory LocalFirstResult.unavailable() =>
      LocalFirstResult<T>._(source: LocalReadSource.unavailable);

  final LocalReadSource source;
  final LocalReadSnapshot<T>? snapshot;
  final LocalDataFreshness freshness;
  final bool isRefreshing;

  T? get value => snapshot?.value;
  bool get hasPendingWrites => snapshot?.hasPendingWrites ?? false;
  bool get isAvailable => snapshot != null;
}

/// Shared read contract for business repositories.
///
/// A cached projection is returned without waiting for the network. Refresh
/// work is best-effort and must persist its own result through the repository.
/// With no local projection, network-disabled callers receive an explicit
/// unavailable result rather than a fabricated empty value.
class LocalFirstContract {
  const LocalFirstContract();

  Future<LocalFirstResult<T>> read<T>({
    required Future<LocalReadSnapshot<T>?> Function() readLocal,
    required Future<LocalReadSnapshot<T>> Function() refresh,
    required bool networkAllowed,
    DateTime? now,
  }) async {
    final currentTime = (now ?? DateTime.now()).toUtc();
    final cached = await readLocal();
    if (cached != null) {
      if (networkAllowed) unawaited(_refreshSafely(refresh));
      return LocalFirstResult<T>.fromLocal(
        cached,
        now: currentTime,
        isRefreshing: networkAllowed,
      );
    }
    if (!networkAllowed) return LocalFirstResult<T>.unavailable();
    final remote = await refresh();
    return LocalFirstResult<T>.fromRemote(remote, now: currentTime);
  }

  Future<void> _refreshSafely<T>(
    Future<LocalReadSnapshot<T>> Function() refresh,
  ) async {
    try {
      await refresh();
    } catch (_) {
      // A background refresh must not replace usable local data with an error.
    }
  }
}
