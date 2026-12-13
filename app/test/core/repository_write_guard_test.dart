import 'dart:async';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/core/database/repository_write_scope.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

/// R103 regression test for the write guard itself.
///
/// The R102/R103 test fixes kept `localDatabaseProvider` alive; this proves that the
/// guard still rejects a write whose company changes WHILE the work is in flight.
/// The guard's contract must never be weakened to make tests pass.
void main() {
  test('guard rejects a company switch that lands mid-write', () async {
    final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    final store = LocalEntityStore(db);
    store.put(type: 'company', id: 'a', payload: {'id': 'a', 'local_only': true});
    store.put(type: 'company', id: 'b', payload: {'id': 'b', 'local_only': true});

    final started = Completer<void>();
    final gate = Completer<void>();
    final probe = FutureProvider<void>(
      (ref) => runRepositoryWork(ref, () async {
        started.complete();
        await gate.future;
      }),
    );

    final c = ProviderContainer(
      overrides: [localDatabaseProvider.overrideWith((ref) async => db)],
    );
    addTearDown(() async {
      c.dispose();
      db.close();
    });
    final keepDbAlive = c.listen(
      localDatabaseProvider,
      (_, _) {},
      fireImmediately: true,
    );
    addTearDown(keepDbAlive.close);
    await c.read(localDatabaseProvider.future);
    c.read(selectedCompanyProvider.notifier).select('a');

    final work = c.read(probe.future);
    await started.future;
    // The write is still in flight: switch company, then release the work.
    c.read(selectedCompanyProvider.notifier).select('b');
    gate.complete();

    await expectLater(work, throwsA(isA<LocalWriteBlocked>()));
  });
}
