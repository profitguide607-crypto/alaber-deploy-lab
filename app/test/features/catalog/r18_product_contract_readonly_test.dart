import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/catalog/catalog_product_request.dart';
import 'package:app/features/catalog/catalog_product_acknowledgement.dart';
import 'package:app/features/catalog/catalog_command_attempt.dart';

void main() {
  const create = CatalogProductCommand.create;
  const update = CatalogProductCommand.update;
  const price = CatalogProductCommand.price;
  const publish = CatalogProductCommand.publish;
  Map<String, dynamic> body() => {
    'categoryId': 'cat',
    'sku': 'SKU',
    'slug': 'product',
    'nameAr': 'للعرض',
    'variants': [
      {'sku': 'V1', 'name': 'اسم', 'priceMinor': 100},
      {'sku': 'V2', 'name': 'اسم آخر'},
    ],
  };
  Map<String, dynamic> ack() => {
    'id': 'P1',
    'status': 'draft',
    'currency': 'YER',
    'variants': [
      {'id': 'I1', 'sku': 'V1', 'priceMinor': 100},
      {'id': 'I2', 'sku': 'V2'},
    ],
  };
  Map<String, dynamic> verify(
    CatalogProductCommand command,
    Map<String, dynamic> sent,
    Object? row, {
    String? target,
  }) => CatalogProductAcknowledgement.verify(
    command,
    'A',
    target,
    sent,
    row,
    currency: 'YER',
  );
  for (final entry in <String, Map<String, dynamic>>{
    'empty': {},
    'no variants': {...body()}..remove('variants'),
    'empty variants': {...body(), 'variants': []},
    'too many': {
      ...body(),
      'variants': List.filled(101, {'sku': 'A', 'name': 'X'}),
    },
    'duplicate sku': {
      ...body(),
      'variants': [
        {'sku': 'X', 'name': 'x'},
        {'sku': 'X', 'name': 'x'},
      ],
    },
    'unknown company alias': {...body(), 'companyId': 'A'},
    'injected posted': {...body(), 'posted': true},
    'injected id': {...body(), 'id': 'invented'},
    'negative price': {
      ...body(),
      'variants': [
        {'sku': 'X', 'name': 'x', 'priceMinor': -1},
      ],
    },
    'fraction price': {
      ...body(),
      'variants': [
        {'sku': 'X', 'name': 'x', 'priceMinor': 0.1},
      ],
    },
    'unsafe price': {
      ...body(),
      'variants': [
        {'sku': 'X', 'name': 'x', 'priceMinor': 9007199254740992},
      ],
    },
    'bad kind': {
      ...body(),
      'variants': [
        {'sku': 'X', 'name': 'x', 'itemKind': 'unknown'},
      ],
    },
    'variant id': {
      ...body(),
      'variants': [
        {'sku': 'X', 'name': 'x', 'id': 'invented'},
      ],
    },
    'long variant name': {
      ...body(),
      'variants': [
        {'sku': 'X', 'name': 'x' * 121},
      ],
    },
    'bad barcode': {
      ...body(),
      'variants': [
        {'sku': 'X', 'name': 'x', 'barcode': 'x' * 81},
      ],
    },
    'bad qr': {
      ...body(),
      'variants': [
        {'sku': 'X', 'name': 'x', 'qrCode': 'x' * 241},
      ],
    },
    'bad date': {
      ...body(),
      'variants': [
        {'sku': 'X', 'name': 'x', 'expiryDate': 'tomorrow'},
      ],
    },
    'null date': {
      ...body(),
      'variants': [
        {'sku': 'X', 'name': 'x', 'expiryDate': null},
      ],
    },
    'blank category': {...body(), 'categoryId': ''},
    'long category': {...body(), 'categoryId': 'x' * 81},
    'bad slug': {...body(), 'slug': 'INVALID SLUG'},
    'long slug': {...body(), 'slug': 'x' * 121},
    'name type': {...body(), 'nameAr': 1},
    'long name': {...body(), 'nameAr': 'ا' * 161},
    'long description': {...body(), 'descriptionAr': 'x' * 4001},
  }.entries) {
    test('request rejects ${entry.key}', () {
      expect(
        () => CatalogProductRequest.snapshot(create, entry.value),
        throwsFormatException,
      );
    });
  }
  test('deep request snapshot cannot mutate variant list or maps after first await', () {
    final source = body();
    final sent = CatalogProductRequest.snapshot(create, source);
    (source['variants'][0] as Map)['priceMinor'] = 999;
    expect(sent['variants'][0]['priceMinor'], 100);
    expect(() => sent['variants'][0]['priceMinor'] = 5, throwsUnsupportedError);
    expect(() => (sent['variants'] as List).clear(), throwsUnsupportedError);
  });
  for (final value in [-1, 0.5, 9007199254740992, null, '100']) {
    test('separate price rejects $value before command', () {
      expect(
        () => CatalogProductRequest.snapshot(price, {'amountMinor': value}),
        throwsFormatException,
      );
    });
  }
  test('update cannot silently set prices or variants and publish accepts no draft fields', () {
    expect(
      () => CatalogProductRequest.snapshot(update, {'variants': []}),
      throwsFormatException,
    );
    expect(
      () => CatalogProductRequest.snapshot(update, {'amountMinor': 1}),
      throwsFormatException,
    );
    expect(
      () => CatalogProductRequest.snapshot(publish, {'status': 'active'}),
      throwsFormatException,
    );
    expect(
      () => CatalogProductRequest.snapshot(update, {}),
      throwsFormatException,
    );
    expect(CatalogProductRequest.snapshot(update, {'nameEn': null}), {
      'nameEn': null,
    });
  });
  for (final entry in <String, Object?>{
    'empty': {},
    'null': null,
    'list': [],
    'missing identity': {...ack()}..remove('id'),
    'blank identity': {...ack(), 'id': ' '},
    'other company': {...ack(), 'company_id': 'B'},
    'alias conflict': {...ack(), 'company_id': 'A', 'companyId': 'B'},
    'pending': {...ack(), 'local_pending': true},
    'ambiguous pending': {...ack(), 'pending': 'unknown'},
    'local substitute': {...ack(), 'local_only': true},
    'active before publish': {...ack(), 'status': 'active'},
    'wrong currency': {...ack(), 'currency': 'USD'},
    'missing variants': {...ack()}..remove('variants'),
    'missing variant': {
      ...ack(),
      'variants': [
        {'id': 'I1', 'sku': 'V1', 'priceMinor': 100},
      ],
    },
    'duplicate ids': {
      ...ack(),
      'variants': [
        {'id': 'I1', 'sku': 'V1', 'priceMinor': 100},
        {'id': 'I1', 'sku': 'V2'},
      ],
    },
    'unknown sku': {
      ...ack(),
      'variants': [
        {'id': 'I1', 'sku': 'V1', 'priceMinor': 100},
        {'id': 'I2', 'sku': 'V3'},
      ],
    },
    'wrong price': {
      ...ack(),
      'variants': [
        {'id': 'I1', 'sku': 'V1', 'priceMinor': 99},
        {'id': 'I2', 'sku': 'V2'},
      ],
    },
    'invented default zero': {
      ...ack(),
      'variants': [
        {'id': 'I1', 'sku': 'V1', 'priceMinor': 100},
        {'id': 'I2', 'sku': 'V2', 'priceMinor': 0},
      ],
    },
    'wrong variant scope': {
      ...ack(),
      'variants': [
        {'id': 'I1', 'sku': 'V1', 'priceMinor': 100, 'productId': 'P2'},
        {'id': 'I2', 'sku': 'V2'},
      ],
    },
  }.entries) {
    test(
      'create ack rejects ${entry.key}',
      () => expect(
        () => verify(create, body(), entry.value),
        throwsFormatException,
      ),
    );
  }
  test('create acknowledgement matches unordered sku identities and price presence', () {
    final result = verify(create, body(), {
      ...ack(),
      'variants': (ack()['variants'] as List).reversed.toList(),
    });
    expect(result['id'], 'P1');
    expect(() => result['variants'][0]['id'] = 'other', throwsUnsupportedError);
    expect(result.containsKey('nameAr'), isFalse);
  });
  const patch = {'nameAr': 'محدث', 'nameEn': ''};
  for (final row in [
    {
      'productId': 'P2',
      'updatedFields': ['nameAr', 'nameEn'],
    },
    {
      'productId': 'P1',
      'updatedFields': ['nameAr'],
    },
    {
      'productId': 'P1',
      'updatedFields': ['nameAr', 'nameAr'],
    },
    {
      'productId': 'P1',
      'updatedFields': ['nameAr', 'priceMinor'],
    },
    {
      'id': 'P2',
      'productId': 'P1',
      'updatedFields': ['nameAr', 'nameEn'],
    },
    {'productId': 'P1', 'updatedFields': null},
  ]) {
    test(
      'update ack rejects mismatched field-set $row',
      () => expect(
        () => verify(update, patch, row, target: 'P1'),
        throwsFormatException,
      ),
    );
  }
  test(
    'update ack accepts exact field list without inventing value readback',
    () {
      final result = verify(update, patch, {
        'productId': 'P1',
        'updatedFields': ['nameEn', 'nameAr'],
      }, target: 'P1');
      expect(result.containsKey('nameAr'), isFalse);
    },
  );
  const priceAck = {
    'variantId': 'I1',
    'amountMinor': 100,
    'currency': 'YER',
    'validFrom': '2026-11-06T00:00:00.000Z',
  };
  for (final patch in [
    {'variantId': 'I2'},
    {'amountMinor': 99},
    {'amountMinor': 100.1},
    {'amount_minor': 99},
    {'currency': 'USD'},
    {'validFrom': 'tomorrow'},
    {'validFrom': '2026-11-06'},
    {'local_pending': true},
  ]) {
    test(
      'price ack rejects independent contract mismatch $patch',
      () => expect(
        () => verify(
          price,
          {'amountMinor': 100},
          {...priceAck, ...patch},
          target: 'I1',
        ),
        throwsFormatException,
      ),
    );
  }
  test(
    'price requires exact amount currency variant and effective timestamp',
    () {
      expect(
        verify(
          price,
          {'amountMinor': 100},
          priceAck,
          target: 'I1',
        )['validFrom'],
        priceAck['validFrom'],
      );
    },
  );
  for (final row in [
    {'productId': 'P2', 'status': 'active', 'variantCount': 1},
    {'productId': 'P1', 'status': 'draft', 'variantCount': 1},
    {'productId': 'P1', 'status': 'active', 'variantCount': 0},
    {'productId': 'P1', 'status': 'active', 'variantCount': 1.5},
    {
      'productId': 'P1',
      'status': 'active',
      'variantCount': 1,
      'local_pending': true,
    },
  ]) {
    test(
      'publish ack rejects incomplete transition $row',
      () => expect(
        () => verify(publish, {}, row, target: 'P1'),
        throwsFormatException,
      ),
    );
  }
  test('publish only accepts exact active server transition', () {
    expect(
      verify(publish, {}, {
        'productId': 'P1',
        'status': 'active',
        'variantCount': 2,
      }, target: 'P1')['status'],
      'active',
    );
  });
  for (final command in CatalogProductCommand.values) {
    final sent = switch (command) {
      CatalogProductCommand.create => body(),
      CatalogProductCommand.update => patch,
      CatalogProductCommand.price => {'amountMinor': 100},
      CatalogProductCommand.publish => <String, dynamic>{},
    };
    final target = command == create
        ? null
        : command == price
        ? 'I1'
        : 'P1';
    final response = switch (command) {
      CatalogProductCommand.create => ack(),
      CatalogProductCommand.update => {
        'productId': 'P1',
        'updatedFields': patch.keys.toList(),
      },
      CatalogProductCommand.price => priceAck,
      CatalogProductCommand.publish => {
        'productId': 'P1',
        'status': 'active',
        'variantCount': 1,
      },
    };
    test(
      '$command lost acknowledgement never caches or submits twice',
      () async {
        var calls = 0, caches = 0;
        await expectLater(
          awaitCatalogProductCommand(
            command: command,
            company: 'A',
            target: target,
            currency: 'YER',
            body: sent,
            isCurrent: () => true,
            send: (_) async {
              calls++;
              throw TimeoutException('callback-only');
            },
            cache: (_, _) {
              caches++;
            },
          ),
          throwsA(isA<TimeoutException>()),
        );
        expect(calls, 1);
        expect(caches, 0);
      },
    );
    test('$command replaced context cannot cache late response', () async {
      var current = true, caches = 0;
      final done = Completer<Object?>();
      final future = awaitCatalogProductCommand(
        command: command,
        company: 'A',
        target: target,
        currency: 'YER',
        body: sent,
        isCurrent: () => current,
        send: (_) => done.future,
        cache: (_, _) {
          caches++;
        },
      );
      current = false;
      final assertion = expectLater(future, throwsStateError);
      done.complete(response);
      await assertion;
      expect(caches, 0);
    });
    test('$command success caches only after valid acknowledgement', () async {
      var calls = 0;
      final result = await awaitCatalogProductCommand(
        command: command,
        company: 'A',
        target: target,
        currency: 'YER',
        body: sent,
        isCurrent: () => true,
        send: (_) async => response,
        cache: (_, _) {
          calls++;
        },
      );
      expect(calls, 1);
      expect(result, response);
    });
  }
  test('screen command boundary blocks simultaneous submit and latches uncertainty', () async {
    final attempt = CatalogCommandAttempt();
    final done = Completer<Map<String, dynamic>>();
    var calls = 0;
    Future<Map<String, dynamic>> action() {
      calls++;
      return done.future;
    }

    final first = attempt.run(isCurrent: () => true, action: action);
    expect(await attempt.run(isCurrent: () => true, action: action), isNull);
    final assertion = expectLater(first, throwsA(isA<TimeoutException>()));
    done.completeError(TimeoutException('callback-only'));
    await assertion;
    expect(attempt.reviewRequired, isTrue);
    expect(await attempt.run(isCurrent: () => true, action: action), isNull);
    expect(calls, 1);
  });
  test('screen boundary never converts pending result to success', () async {
    final a = CatalogCommandAttempt();
    await expectLater(
      a.run(isCurrent: () => true, action: () async => {'local_pending': true}),
      throwsStateError,
    );
    expect(a.reviewRequired, isTrue);
  });
  test('disposed boundary never returns late success', () async {
    final a = CatalogCommandAttempt();
    final done = Completer<Map<String, dynamic>>();
    final future = a.run(isCurrent: () => true, action: () => done.future);
    a.dispose();
    final assertion = expectLater(future, throwsStateError);
    done.complete({'id': 'ack'});
    await assertion;
  });
}
