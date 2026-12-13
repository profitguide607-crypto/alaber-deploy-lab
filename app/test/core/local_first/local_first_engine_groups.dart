part of 'local_first_engine_test.dart';

void registerAdditionalEngineGroups() {
  group('OutboxWorker', () {
    late CommonDatabase db;
    late OutboxStore store;

    setUp(() {
      db = _open();
      MigrationRunner(db).run();
      store = OutboxStore(db);
      store.enqueue(
        entityType: 'order',
        entityId: 'ord_1',
        operation: 'create',
        payload: const {'total_minor': 1500},
        scopeKey: 's',
      );
    });

    test('a successful send empties the queue', () async {
      final worker = OutboxWorker(
        store: store,
        transport: _FakeTransport((_) async => const OutboxSendResult.applied(serverVersion: 4)),
      );
      final report = await worker.drain();
      expect(report.sent, 1);
      expect(report.isClean, isTrue);
      expect(store.counts()[OutboxState.done], 1);
      final row = db.select('SELECT version FROM lf_outbox').single;
      expect(row['version'], 4);
    });

    test('a retryable failure keeps the row alive for a later pass', () async {
      final worker = OutboxWorker(
        store: store,
        transport: _FakeTransport((_) async => const OutboxSendResult.retryable('503')),
      );
      final report = await worker.drain();
      expect(report.failed, 1);
      expect(store.counts()[OutboxState.failed], 1);
      expect(store.counts()[OutboxState.dead], 0);
    });

    test('five retryable failures end in the dead-letter queue', () async {
      final worker = OutboxWorker(
        store: store,
        transport: _FakeTransport((_) async => const OutboxSendResult.retryable('503')),
        maxAttempts: 5,
      );
      for (var i = 0; i < 5; i++) {
        // Force each pass to see the row as due.
        db.execute('UPDATE lf_outbox SET next_attempt_at_ms=0, state=\'pending\'');
        await worker.drain();
      }
      expect(store.counts()[OutboxState.dead], 1);
      expect(store.counts()[OutboxState.done], 0);
    });

    test('a permanent rejection is dead-lettered on the first pass', () async {
      final worker = OutboxWorker(
        store: store,
        transport: _FakeTransport(
          (_) async => const OutboxSendResult.permanent('validation: total_minor required'),
        ),
      );
      final report = await worker.drain();
      expect(report.deadLettered, 1);
      expect(store.counts()[OutboxState.dead], 1);
      final row = db.select('SELECT attempts FROM lf_outbox').single;
      expect(row['attempts'], 1, reason: 'no point retrying a permanent rejection');
    });

    test('an auth failure stops the pass instead of burning the queue', () async {
      store.enqueue(
        entityType: 'order',
        entityId: 'ord_2',
        operation: 'create',
        payload: const {'total_minor': 2},
        scopeKey: 's',
      );
      final worker = OutboxWorker(
        store: store,
        transport: _FakeTransport(
          (_) async => const OutboxSendResult.auth('401 token expired'),
        ),
      );
      final report = await worker.drain();
      expect(report.stoppedOnAuth, isTrue);
      expect(report.sent, 0);
      // The untouched second row proves the pass stopped rather than continuing.
      expect(store.counts().pendingWrites, greaterThanOrEqualTo(1));
    });

    test('a transport that throws is treated as retryable, not fatal', () async {
      final worker = OutboxWorker(
        store: store,
        transport: _FakeTransport((_) async => throw StateError('socket closed')),
      );
      final report = await worker.drain();
      expect(report.failed, 1);
      expect(store.counts()[OutboxState.failed], 1);
    });

    test('entries are sent in creation order', () async {
      final seen = <String>[];
      for (var i = 2; i <= 4; i++) {
        store.enqueue(
          entityType: 'order',
          entityId: 'ord_$i',
          operation: 'create',
          payload: {'total_minor': i},
          scopeKey: 's',
          operationId: 'op_ordered_$i',
        );
      }
      final worker = OutboxWorker(
        store: store,
        transport: _FakeTransport((entry) async {
          seen.add(entry.operationId);
          return const OutboxSendResult.applied();
        }),
      );
      await worker.drain();
      expect(seen.length, 4);
      expect(seen.last, 'op_ordered_4');
    });

    test('drainUntilEmpty stops instead of spinning on a poison entry', () async {
      final worker = OutboxWorker(
        store: store,
        transport: _FakeTransport((_) async => const OutboxSendResult.retryable('409 loop')),
        maxAttempts: 100,
      );
      final report = await worker.drainUntilEmpty(maxPasses: 3);
      // One attempt is spent, then the backoff moves the row out of the due
      // window and the loop exits instead of spinning on the same entry.
      expect(report.failed, 1);
      expect(store.counts()[OutboxState.done], 0);
      expect(store.counts()[OutboxState.failed], 1);
      expect(store.counts()[OutboxState.dead], 0);
    });
  });

  group('ConflictResolver', () {
    late CommonDatabase db;
    late ConflictResolver resolver;

    setUp(() {
      db = _open();
      MigrationRunner(db).run();
      resolver = ConflictResolver(db);
    });

    test('financial documents are parked for a human, never auto-resolved', () {
      for (final type in ['journal_entry', 'invoice', 'payment', 'tax_snapshot']) {
        expect(resolver.policyFor(type), ConflictPolicy.manual, reason: type);
      }
      final merged = resolver.record(
        operationId: 'op_1',
        entityType: 'journal_entry',
        entityId: 'e1',
        clientPayload: const {'total_minor': 100},
        serverPayload: const {'total_minor': 90},
      );
      expect(merged, isNull);
      expect(resolver.pendingCount(), 1);
      expect(resolver.pending().single.isResolved, isFalse);
    });

    test('both payloads survive the decision, so nothing is silently lost', () {
      resolver.record(
        operationId: 'op_1',
        entityType: 'product',
        entityId: 'p1',
        clientPayload: const {'name': 'local', 'price_minor': 500},
        serverPayload: const {'name': 'remote', 'price_minor': 500},
      );
      final record = resolver.history().single;
      expect(record.clientPayload['name'], 'local');
      expect(record.serverPayload['name'], 'remote');
      expect(record.policy, ConflictPolicy.clientWins);
      expect(record.mergedPayload?['name'], 'local');
      expect(record.isResolved, isTrue);
    });

    test('server_wins keeps the server value for stock', () {
      final merged = resolver.record(
        operationId: 'op_2',
        entityType: 'stock_ledger',
        entityId: 's1',
        clientPayload: const {'quantity_delta': 5},
        serverPayload: const {'quantity_delta': -2},
      );
      expect(merged?['quantity_delta'], -2);
    });

    test('a manual decision is timestamped and disappears from pending', () {
      resolver.record(
        operationId: 'op_3',
        entityType: 'invoice',
        entityId: 'i1',
        clientPayload: const {'total_minor': 100},
        serverPayload: const {'total_minor': 80},
      );
      final pending = resolver.pending().single;
      resolver.resolveManually(pending.id, chosenPayload: const {'total_minor': 80});
      expect(resolver.pendingCount(), 0);
      final resolved = resolver.history().single;
      expect(resolved.isResolved, isTrue);
      expect(resolved.resolvedAtMs, isNotNull);
      expect(resolved.mergedPayload?['total_minor'], 80);
    });

    test('field merge takes the side that actually changed', () {
      final merged = ConflictResolver.mergeFields(
        base: const {'name': 'A', 'price_minor': 100, 'note': 'x'},
        client: const {'name': 'A', 'price_minor': 150, 'note': 'x'},
        server: const {'name': 'B', 'price_minor': 100, 'note': 'x'},
      );
      expect(merged['name'], 'B', reason: 'client did not touch name');
      expect(merged['price_minor'], 150, reason: 'server did not touch price');
    });

    test('a null redaction on the server is not resurrected locally', () {
      final merged = ConflictResolver.mergeFields(
        base: const {'phone': '0500000000', 'name': 'A'},
        client: const {'phone': '0500000000', 'name': 'A'},
        server: const {'phone': null, 'name': 'A'},
      );
      expect(merged['phone'], isNull);
    });

    test('the id is never taken from the client', () {
      final merged = ConflictResolver.mergeFields(
        client: const {'id': 'forged', 'name': 'x'},
        server: const {'id': 'real', 'name': 'x'},
      );
      expect(merged['id'], 'real');
    });

    test('an unknown entity type defaults to manual rather than guessing', () {
      expect(resolver.policyFor('mystery_entity'), ConflictPolicy.manual);
    });

    test('invalid policy names are rejected', () {
      expect(
        () => conflictPolicyFromName('whatever'),
        throwsA(isA<ArgumentError>()),
      );
      expect(conflictPolicyName(ConflictPolicy.fieldMerge), 'field_merge');
    });
  });

  group('LedgerGuard', () {
    test('a balanced two-line entry passes', () {
      final check = LedgerGuard.check(const [
        LedgerLine(accountId: 'cash', debitMinor: 1000, creditMinor: 0),
        LedgerLine(accountId: 'sales', debitMinor: 0, creditMinor: 1000),
      ]);
      expect(check.isBalanced, isTrue);
      expect(check.debitTotalMinor, 1000);
      expect(check.creditTotalMinor, 1000);
      expect(check.differenceMinor, 0);
    });

    test('an off-by-one minor unit is caught, not rounded away', () {
      final check = LedgerGuard.check(const [
        LedgerLine(accountId: 'cash', debitMinor: 1001, creditMinor: 0),
        LedgerLine(accountId: 'sales', debitMinor: 0, creditMinor: 1000),
      ]);
      expect(check.isBalanced, isFalse);
      expect(check.differenceMinor, 1);
      expect(
        check.violations.map((v) => v.problem),
        contains(LedgerProblem.unbalanced),
      );
    });

    test('an empty entry is rejected', () {
      expect(LedgerGuard.check(const []).violations.single.problem, LedgerProblem.noLines);
    });

    test('a single line is rejected even when debit equals credit', () {
      final check = LedgerGuard.check(const [
        LedgerLine(accountId: 'a', debitMinor: 0, creditMinor: 0),
      ]);
      expect(check.isBalanced, isFalse);
    });

    test('a line with both directions is rejected', () {
      final check = LedgerGuard.check(const [
        LedgerLine(accountId: 'a', debitMinor: 100, creditMinor: 100),
        LedgerLine(accountId: 'b', debitMinor: 0, creditMinor: 100),
      ]);
      expect(
        check.violations.map((v) => v.problem),
        contains(LedgerProblem.lineWithBothDirections),
      );
    });

    test('negative amounts are rejected', () {
      final check = LedgerGuard.check(const [
        LedgerLine(accountId: 'a', debitMinor: -100, creditMinor: 0),
        LedgerLine(accountId: 'b', debitMinor: 0, creditMinor: -100),
      ]);
      expect(
        check.violations.map((v) => v.problem),
        contains(LedgerProblem.negativeAmount),
      );
    });

    test('the same account twice on one side is rejected', () {
      final check = LedgerGuard.check(const [
        LedgerLine(accountId: 'a', debitMinor: 50, creditMinor: 0),
        LedgerLine(accountId: 'a', debitMinor: 50, creditMinor: 0),
        LedgerLine(accountId: 'b', debitMinor: 0, creditMinor: 100),
      ]);
      expect(
        check.violations.map((v) => v.problem),
        contains(LedgerProblem.duplicateAccountOnSameSide),
      );
    });

    test('the same account on both sides is legitimate and allowed', () {
      final check = LedgerGuard.check(const [
        LedgerLine(accountId: 'a', debitMinor: 100, creditMinor: 0),
        LedgerLine(accountId: 'a', debitMinor: 0, creditMinor: 100),
      ]);
      expect(check.isBalanced, isTrue);
    });

    test('a nine-line entry balances exactly', () {
      final lines = <LedgerLine>[
        for (var i = 0; i < 4; i++)
          LedgerLine(accountId: 'd$i', debitMinor: 250, creditMinor: 0),
        for (var i = 0; i < 5; i++)
          LedgerLine(accountId: 'c$i', debitMinor: 0, creditMinor: 200),
      ];
      final check = LedgerGuard.check(lines);
      expect(check.debitTotalMinor, 1000);
      expect(check.creditTotalMinor, 1000);
      expect(check.isBalanced, isTrue);
    });

    test('require throws with the reason attached', () {
      expect(
        () => LedgerGuard.require(const [
          LedgerLine(accountId: 'a', debitMinor: 10, creditMinor: 0),
          LedgerLine(accountId: 'b', debitMinor: 0, creditMinor: 9),
        ]),
        throwsA(isA<LedgerRejected>()),
      );
    });

    test('signed movement follows the normal balance', () {
      expect(
        const LedgerLine(accountId: 'a', debitMinor: 100, creditMinor: 0).signedAmount,
        100,
      );
      expect(
        const LedgerLine(accountId: 'a', debitMinor: 0, creditMinor: 100).signedAmount,
        -100,
      );
    });
  });
}
