import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/catalog/inventory_command_attempt.dart';

// Inert callback/value fixtures only. No stock repository, database or API.
void main() {
  const key = 'stock-ui-fixture-key-0001';
  const data = <String, dynamic>{
    'type': 'opening',
    'reference': 'display-only',
    'lines': [
      {'variantId': 'V', 'quantity': 2, 'unitCostMinor': 3},
    ],
  };
  Map<String, dynamic> reply() => {
    'id': 'display-receipt',
    'receiptNumber': 'display-number',
    'type': 'opening',
    'companyId': 'A',
    'warehouseId': 'W',
    'currency': 'YER',
    'netMinor': 6,
    'taxMinor': 0,
    'totalMinor': 6,
    'lines': [
      {'variantId': 'V', 'quantity': 2, 'unitCostMinor': 3},
    ],
  };
  InventoryCommandOutcome verify(Map<String, dynamic> row) =>
      InventoryCommandReply.verify(
        row,
        company: 'A',
        warehouse: 'W',
        variant: null,
        currency: 'YER',
        receipt: true,
        data: data,
        key: key,
      );
  for (final patch in <String, Map<String, dynamic>>{
    'empty id': {'id': ''},
    'wrong company': {'companyId': 'B'},
    'conflicting scope': {'company_id': 'B'},
    'wrong warehouse': {'warehouseId': 'OTHER'},
    'wrong currency': {'currency': 'USD'},
    'wrong type': {'type': 'purchase'},
    'no number': {'receiptNumber': null},
    'pending only': {'local_pending': true},
    'ambiguous pending': {'pending': 'unknown'},
    'not posted': {'posted': false},
    'wrong key': {'idempotencyKey': 'different'},
    'noninteger total': {'totalMinor': 6.5},
    'wrong tax total': {'taxMinor': 1},
    'wrong net': {'netMinor': 5},
    'negative tax': {'taxMinor': -1},
    'empty lines': {'lines': []},
    'wrong quantity': {
      'lines': [
        {'variantId': 'V', 'quantity': 3, 'unitCostMinor': 3},
      ],
    },
    'wrong cost': {
      'lines': [
        {'variantId': 'V', 'quantity': 2, 'unitCostMinor': 4},
      ],
    },
    'other variant': {
      'lines': [
        {'variantId': 'OTHER', 'quantity': 2, 'unitCostMinor': 3},
      ],
    },
    'duplicate lines': {
      'lines': [
        {'variantId': 'V', 'quantity': 1, 'unitCostMinor': 3},
        {'variantId': 'V', 'quantity': 1, 'unitCostMinor': 3},
      ],
    },
  }.entries) {
    test(
      'receipt reply rejects ${patch.key}',
      () => expect(
        () => verify({...reply(), ...patch.value}),
        throwsFormatException,
      ),
    );
  }
  test('exact source-shaped reply is distinguished from pending', () {
    expect(verify(reply()), InventoryCommandOutcome.posted);
  });
  Map<String, dynamic> pending() => {
    'companyId': 'A',
    'warehouseId': 'W',
    'idempotencyKey': key,
    'local_pending': true,
    'requires_online_commit': true,
  };
  test(
    'explicit pending is not posted',
    () => expect(verify(pending()), InventoryCommandOutcome.pending),
  );
  for (final patch in [
    {'companyId': 'B'},
    {'warehouseId': 'X'},
    {'idempotencyKey': 'other'},
    {'posted': true},
  ]) {
    test(
      'pending scope and original key must match $patch',
      () =>
          expect(() => verify({...pending(), ...patch}), throwsFormatException),
    );
  }
  final local = {
    'company_id': 'A',
    'warehouse_id': 'W',
    'local_only': true,
    'local_pending': true,
    'posted': false,
    'unposted_local': true,
    'pending_details': {
      'status': 'unposted_local',
      'posted': false,
      'idempotency_key': key,
    },
  };
  test(
    'unposted local draft never becomes official stock',
    () => expect(verify(local), InventoryCommandOutcome.unpostedLocal),
  );
  test(
    'unposted local draft requires explicit false posted and retained key',
    () =>
        expect(() => verify({...local, 'posted': true}), throwsFormatException),
  );
  const adjust = {
    'direction': 'decrease',
    'reference': 'display-only',
    'quantity': 2,
  };
  Map<String, dynamic> adjustment() => {
    'id': 'display-adjustment',
    'receiptNumber': 'display-number',
    'type': 'adjustment',
    'direction': 'decrease',
    'variantId': 'V',
    'quantity': 2,
    'unitCostMinor': 3,
    'totalMinor': 6,
    'currency': 'YER',
  };
  for (final patch in [
    {'direction': 'increase'},
    {'variantId': 'OTHER'},
    {'quantity': 3},
    {'unitCostMinor': -1},
    {'totalMinor': 5},
    {'currency': 'USD'},
  ]) {
    test(
      'adjustment contract rejects $patch',
      () => expect(
        () => InventoryCommandReply.verify(
          {...adjustment(), ...patch},
          company: 'A',
          warehouse: 'W',
          variant: 'V',
          currency: 'YER',
          receipt: false,
          data: adjust,
          key: key,
        ),
        throwsFormatException,
      ),
    );
  }
  test(
    'adjustment uses server-returned carrying cost rather than inventing a decrease cost',
    () => expect(
      InventoryCommandReply.verify(
        adjustment(),
        company: 'A',
        warehouse: 'W',
        variant: 'V',
        currency: 'YER',
        receipt: false,
        data: adjust,
        key: key,
      ),
      InventoryCommandOutcome.posted,
    ),
  );
  Future<InventoryCommandOutcome?> run(
    InventoryCommandAttempt a,
    Future<Map<String, dynamic>> Function(String, Map<String, dynamic>) send, {
    bool Function()? current,
    Map<String, dynamic>? input,
    String Function()? newKey,
  }) => a.run(
    company: 'A',
    warehouse: 'W',
    variant: null,
    currency: 'YER',
    receipt: true,
    data: input ?? data,
    newKey: newKey ?? () => key,
    isCurrent: current ?? () => true,
    send: send,
  );
  test(
    'pending preserves original key and locks alternate or duplicate submit',
    () async {
      final a = InventoryCommandAttempt();
      var minted = 0, calls = 0;
      expect(
        await run(
          a,
          (k, _) async {
            calls++;
            expect(k, key);
            return pending();
          },
          newKey: () {
            minted++;
            return key;
          },
        ),
        InventoryCommandOutcome.pending,
      );
      expect(a.key, key);
      expect(a.reviewRequired, isTrue);
      expect(
        await run(a, (_, _) async {
          calls++;
          return reply();
        }, input: {...data, 'reference': 'changed'}),
        isNull,
      );
      expect(calls, 1);
      expect(minted, 1);
      expect(a.key, key);
    },
  );
  test('lost response preserves key, does not automatically retry or clear on error', () async {
    final a = InventoryCommandAttempt();
    var calls = 0;
    await expectLater(
      run(a, (_, _) async {
        calls++;
        throw TimeoutException('inert callback');
      }),
      throwsA(isA<TimeoutException>()),
    );
    expect(a.key, key);
    expect(a.reviewRequired, isTrue);
    expect(
      await run(a, (_, _) async {
        calls++;
        return reply();
      }),
      isNull,
    );
    expect(calls, 1);
  });
  test('unposted local response retains key and review latch', () async {
    final a = InventoryCommandAttempt();
    await run(a, (_, _) async => local);
    expect(a.key, key);
    expect(a.reviewRequired, isTrue);
  });
  test('only exact acknowledged posted result consumes key', () async {
    final a = InventoryCommandAttempt();
    expect(
      await run(a, (_, _) async => reply()),
      InventoryCommandOutcome.posted,
    );
    expect(a.key, isNull);
    expect(a.reviewRequired, isFalse);
    expect(a.busy, isFalse);
  });
  test('in-flight duplicate cannot mint another key', () async {
    final a = InventoryCommandAttempt();
    final done = Completer<Map<String, dynamic>>();
    var minted = 0;
    final first = run(
      a,
      (_, _) => done.future,
      newKey: () {
        minted++;
        return key;
      },
    );
    expect(
      await run(
        a,
        (_, _) async => reply(),
        newKey: () {
          minted++;
          return 'other';
        },
      ),
      isNull,
    );
    done.complete(reply());
    await first;
    expect(minted, 1);
  });
  test('context replacement retains key and cannot report posting', () async {
    final a = InventoryCommandAttempt();
    final done = Completer<Map<String, dynamic>>();
    var current = true;
    final result = run(a, (_, _) => done.future, current: () => current);
    current = false;
    final assertion = expectLater(result, throwsStateError);
    done.complete(reply());
    await assertion;
    expect(a.key, key);
    expect(a.reviewRequired, isTrue);
  });
  test('snapshot is deep immutable even if source or transport callback attempts mutation', () async {
    final a = InventoryCommandAttempt();
    final input = <String, dynamic>{
      ...data,
      'lines': [
        {'variantId': 'V', 'quantity': 2, 'unitCostMinor': 3},
      ],
    };
    final done = Completer<Map<String, dynamic>>();
    Map<String, dynamic>? sent;
    final result = run(a, (_, wire) {
      sent = wire;
      return done.future;
    }, input: input);
    input['lines'][0]['quantity'] = 999;
    expect(sent!['lines'][0]['quantity'], 2);
    expect(() => sent!['lines'][0]['quantity'] = 4, throwsUnsupportedError);
    done.complete(reply());
    await result;
  });
  test('stale pre-submit context mints no key and sends nothing', () async {
    final a = InventoryCommandAttempt();
    var calls = 0;
    await expectLater(
      run(a, (_, _) async {
        calls++;
        return reply();
      }, current: () => false),
      throwsStateError,
    );
    expect(calls, 0);
    expect(a.key, isNull);
  });
  test('disposal cannot publish a late confirmed result', () async {
    final a = InventoryCommandAttempt();
    final done = Completer<Map<String, dynamic>>();
    final result = run(a, (_, _) => done.future);
    a.dispose();
    final assertion = expectLater(result, throwsStateError);
    done.complete(reply());
    await assertion;
    expect(a.key, key);
  });
}
