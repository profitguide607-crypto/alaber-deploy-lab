import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/catalog/catalog_product_request.dart';
import 'package:app/features/catalog/catalog_product_acknowledgement.dart';
import 'package:app/features/catalog/catalog_command_attempt.dart';

void main() {
  for (final date in [
    '2026-02-30',
    '2026-13-01',
    '2026-11-06T24:00:00Z',
    '2026-11-06T00:60:00Z',
    '2026-11-06T00:00:60Z',
    '2026-11-06T00:00:00+30:00',
  ]) {
    test('ISO must not normalize invalid calendar value $date', () {
      expect(CatalogProductRequest.isoDate(date), isFalse);
    });
  }
  for (final date in [
    '2024-02-29',
    '2026-11-06',
    '2026-11-06T00:00:00.000Z',
    '2026-11-06T00:00:00+03:00',
  ]) {
    test('valid ISO calendar $date stays accepted', () {
      expect(CatalogProductRequest.isoDate(date), isTrue);
    });
  }
  for (final flag in ['local_pending', 'pending', 'local_only']) {
    test('create cannot accept nested $flag variant substitute', () {
      expect(
        () => CatalogProductAcknowledgement.verify(
          CatalogProductCommand.create,
          'A',
          null,
          {
            'variants': [
              {'sku': 'V'},
            ],
          },
          {
            'id': 'P',
            'status': 'draft',
            'currency': 'YER',
            'variants': [
              {'id': 'I', 'sku': 'V', flag: true},
            ],
          },
          currency: 'YER',
        ),
        throwsFormatException,
      );
    });
  }
  test('publication count must remain a safe integer', () {
    expect(
      () => CatalogProductAcknowledgement.verify(
        CatalogProductCommand.publish,
        'A',
        'P',
        {},
        {
          'productId': 'P',
          'status': 'active',
          'variantCount': 9007199254740992,
        },
        currency: 'YER',
      ),
      throwsFormatException,
    );
  });
  test('unavailable context blocks action before invocation', () async {
    final attempt = CatalogCommandAttempt();
    var calls = 0;
    await expectLater(
      attempt.run(
        isCurrent: () => false,
        action: () async {
          calls++;
          return {};
        },
      ),
      throwsStateError,
    );
    expect(calls, 0);
    expect(attempt.reviewRequired, isTrue);
  });
  test('context callback errors fail closed and latch review', () async {
    final attempt = CatalogCommandAttempt();
    await expectLater(
      attempt.run(
        isCurrent: () => throw StateError('disposed provider'),
        action: () async => {},
      ),
      throwsStateError,
    );
    expect(attempt.reviewRequired, isTrue);
  });
  test(
    'success permits another explicit action rather than automatic replay',
    () async {
      final attempt = CatalogCommandAttempt();
      var calls = 0;
      Future<Map<String, dynamic>> action() async {
        calls++;
        return {'id': 'ack'};
      }

      expect(await attempt.run(isCurrent: () => true, action: action), {
        'id': 'ack',
      });
      expect(calls, 1);
      expect(attempt.busy, isFalse);
      expect(attempt.reviewRequired, isFalse);
      await attempt.run(isCurrent: () => true, action: action);
      expect(calls, 2);
    },
  );
  test('cache failure propagates and prevents misleading success', () async {
    var sends = 0;
    await expectLater(
      awaitCatalogProductCommand(
        command: CatalogProductCommand.update,
        company: 'A',
        target: 'P',
        currency: 'YER',
        body: {'nameAr': 'جديد'},
        isCurrent: () => true,
        send: (_) async {
          sends++;
          return {
            'productId': 'P',
            'updatedFields': ['nameAr'],
          };
        },
        cache: (_, _) => throw StateError('write rejected'),
      ),
      throwsStateError,
    );
    expect(sends, 1);
  });
  test('late current-context failure cannot escape via a different explicit action', () async {
    final a = CatalogCommandAttempt();
    var current = true;
    final done = Completer<Map<String, dynamic>>();
    final result = a.run(isCurrent: () => current, action: () => done.future);
    current = false;
    final assertion = expectLater(result, throwsStateError);
    done.complete({'id': 'ack'});
    await assertion;
    expect(a.reviewRequired, isTrue);
    expect(
      await a.run(isCurrent: () => true, action: () async => {'id': 'other'}),
      isNull,
    );
  });
}
