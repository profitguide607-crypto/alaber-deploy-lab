import 'dart:async';

import 'package:app/features/catalog/catalog_category_acknowledgement.dart';
import 'package:flutter_test/flutter_test.dart';

// In-memory value maps and callbacks only: no SQL, transport or business data.
void main() {
  const body = <String, dynamic>{'slug': 'sample', 'nameAr': 'تصنيف'};
  const ack = <String, dynamic>{'id': 'ack-id', ...body};
  test(
    'server exact declared fields accepted without invented translation',
    () {
      final result = CatalogCategoryAcknowledgement.verify('A', body, ack);
      expect(result, ack);
      expect(result.containsKey('nameEn'), isFalse);
      expect(() => result['id'] = 'other', throwsUnsupportedError);
    },
  );
  final invalidDrafts = <String, Map<String, dynamic>>{
    'missing slug': {'nameAr': 'تصنيف'},
    'invalid slug': {...body, 'slug': 'Invalid Slug'},
    'long slug': {...body, 'slug': 'x' * 81},
    'blank name': {...body, 'nameAr': ' '},
    'short name': {...body, 'nameAr': 'ا'},
    'long name': {...body, 'nameAr': 'ا' * 121},
    'wrong name type': {...body, 'nameAr': 7},
    'long translation': {...body, 'nameEn': 'x' * 121},
    'translation type': {...body, 'nameEn': 9},
    'scope mismatch': {...body, 'companyId': 'B'},
    'scope alias contradiction': {...body, 'company_id': 'A', 'companyId': 'B'},
    'financial key': {...body, 'amountMinor': 100},
    'invented identity': {...body, 'id': 'client-id'},
    'parent transition': {...body, 'parentId': 'parent'},
    'negative sort': {...body, 'sortOrder': -1},
    'fractional sort': {...body, 'sortOrder': 0.5},
    'excessive sort': {...body, 'sortOrder': 100001},
  };
  for (final entry in invalidDrafts.entries) {
    test('draft rejects ${entry.key}', () {
      expect(
        () => CatalogCategoryAcknowledgement.draft('A', entry.value),
        throwsFormatException,
      );
    });
  }
  test(
    'draft trims names and strips routing aliases using declared DTO limits',
    () {
      final source = {
        ...body,
        'nameAr': ' تصنيف ',
        'nameEn': ' label ',
        'companyId': 'A',
        'sortOrder': 100000,
      };
      final result = CatalogCategoryAcknowledgement.draft('A', source);
      source['nameAr'] = 'changed';
      expect(result, {...body, 'nameEn': 'label', 'sortOrder': 100000});
      expect(() => result['slug'] = 'other', throwsUnsupportedError);
    },
  );
  final invalidAcks = <String, Object?>{
    'null': null,
    'list': [],
    'non string key': {1: 'bad'},
    'empty': {},
    'missing id': body,
    'blank id': {...ack, 'id': ' '},
    'whitespace id': {...ack, 'id': ' id'},
    'non string id': {...ack, 'id': 5},
    'other slug': {...ack, 'slug': 'different'},
    'other name': {...ack, 'nameAr': 'آخر'},
    'conflicting name alias': {...ack, 'name_ar': 'آخر'},
    'other company': {...ack, 'companyId': 'B'},
    'other cache scope': {...ack, '_company': 'B'},
    'contradictory scope': {...ack, 'companyId': 'A', 'company_id': 'B'},
    'pending': {...ack, 'local_pending': true},
    'numeric pending': {...ack, 'local_pending': 1},
    'ambiguous pending flag': {...ack, 'local_pending': 'unknown'},
    'pending alternate': {...ack, 'pending': true},
    'local substitution': {...ack, 'local_only': true},
    'inactive': {...ack, 'is_active': false},
  };
  for (final entry in invalidAcks.entries) {
    test('ack rejects ${entry.key}', () {
      expect(
        () => CatalogCategoryAcknowledgement.verify('A', body, entry.value),
        throwsFormatException,
      );
    });
  }
  test('optional returned translation must match when provided', () {
    expect(
      () => CatalogCategoryAcknowledgement.verify(
        'A',
        {...body, 'nameEn': 'label'},
        {...ack, 'nameEn': 'wrong'},
      ),
      throwsFormatException,
    );
  });
  test('local readback requires explicit local company and local flag', () {
    expect(
      () => CatalogCategoryAcknowledgement.verify('A', body, ack, local: true),
      throwsFormatException,
    );
    expect(
      CatalogCategoryAcknowledgement.verify('A', body, {
        ...ack,
        'company_id': 'A',
        'local_only': true,
      }, local: true)['id'],
      'ack-id',
    );
  });
  test('empty requested company cannot authorize even valid ack', () {
    expect(
      () => CatalogCategoryAcknowledgement.verify('', body, ack),
      throwsFormatException,
    );
  });
  test(
    'late response cannot cache or report success in replaced context',
    () async {
      var current = true;
      var cached = 0;
      final pending = Completer<Map<String, dynamic>>();
      final result = awaitCatalogCategoryCreate(
        company: 'A',
        body: body,
        isCurrent: () => current,
        send: (_) => pending.future,
        cache: (_) => cached++,
      );
      current = false;
      final assertion = expectLater(result, throwsStateError);
      pending.complete(ack);
      await assertion;
      expect(cached, 0);
    },
  );
  test('invalid pre-await context cannot send or cache', () async {
    var calls = 0;
    await expectLater(
      awaitCatalogCategoryCreate(
        company: 'A',
        body: body,
        isCurrent: () => false,
        send: (_) async {
          calls++;
          return ack;
        },
        cache: (_) => calls++,
      ),
      throwsStateError,
    );
    expect(calls, 0);
  });
  test('lost response sends once with no fallback callback or cache', () async {
    var sent = 0, cached = 0;
    await expectLater(
      awaitCatalogCategoryCreate(
        company: 'A',
        body: body,
        isCurrent: () => true,
        send: (_) async {
          sent++;
          throw TimeoutException('callback only');
        },
        cache: (_) => cached++,
      ),
      throwsA(isA<TimeoutException>()),
    );
    expect(sent, 1);
    expect(cached, 0);
  });
  test('mismatched acknowledgement never reaches cache', () async {
    var cached = 0;
    await expectLater(
      awaitCatalogCategoryCreate(
        company: 'A',
        body: body,
        isCurrent: () => true,
        send: (_) async => {...ack, 'slug': 'wrong'},
        cache: (_) => cached++,
      ),
      throwsFormatException,
    );
    expect(cached, 0);
  });
  test('cache failure propagates rather than claims success', () async {
    await expectLater(
      awaitCatalogCategoryCreate(
        company: 'A',
        body: body,
        isCurrent: () => true,
        send: (_) async => ack,
        cache: (_) => throw StateError('callback failure'),
      ),
      throwsStateError,
    );
  });
  test(
    'source input cannot mutate submitted body while response is pending',
    () async {
      final source = {...body};
      final pending = Completer<Map<String, dynamic>>();
      Map<String, dynamic>? submitted;
      final result = awaitCatalogCategoryCreate(
        company: 'A',
        body: source,
        isCurrent: () => true,
        send: (data) {
          submitted = data;
          return pending.future;
        },
        cache: (_) {},
      );
      source['slug'] = 'changed';
      pending.complete(ack);
      expect((await result)['slug'], 'sample');
      expect(submitted, body);
    },
  );
}
