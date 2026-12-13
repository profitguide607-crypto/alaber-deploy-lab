import 'dart:convert';

import 'package:app/features/auth/auth_repository.dart';
import 'package:app/features/company/category_tree_policy.dart';
import 'package:app/features/company/company_categories_repository.dart';
import 'package:flutter_test/flutter_test.dart';

// In-memory value objects only. No database, API, store writes or categories.
Map<String, dynamic> row(String id, {String? parent, String company = 'A'}) => {
  'id': id,
  '_company': company,
  'name_ar': 'Display',
  'parent_id': parent,
};
SessionUser actor({
  String company = 'A',
  bool permission = true,
  bool active = true,
  bool local = true,
  bool change = false,
}) => SessionUser.fromJson({
  'id': 'presentation-user',
  'email': 'display@example.invalid',
  'is_active': active,
  'local_only': local,
  'must_change_password': change,
  'companyRoles': [
    {
      'companyId': company,
      'roles': <String>[],
      'permissions': permission ? ['catalog:write'] : <String>[],
    },
  ],
});

void main() {
  test('unscoped and foreign rows are isolated without mutation', () {
    final rows = [
      row('a'),
      row('b', company: 'B'),
      {'id': 'legacy'},
    ];
    final before = jsonEncode(rows);
    expect(CategoryTreePolicy.visible(rows, 'A').map((r) => r['id']), ['a']);
    expect(jsonEncode(rows), before);
  });
  test('scope aliases must all agree', () {
    expect(
      CategoryTreePolicy.owned({...row('x'), 'company_id': 'B'}, 'A'),
      isFalse,
    );
    expect(
      CategoryTreePolicy.owned({...row('x'), 'companyId': ''}, 'A'),
      isFalse,
    );
    expect(
      CategoryTreePolicy.owned({...row('x'), 'company_id': 'A'}, 'A'),
      isTrue,
    );
  });
  test('duplicate identities including foreign duplicates are isolated', () {
    expect(
      CategoryTreePolicy.visible([row('x'), row('x', company: 'B')], 'A'),
      isEmpty,
    );
  });
  test('blank numeric or missing identities are not projected', () {
    expect(
      CategoryTreePolicy.visible([
        {...row('x'), 'id': 7},
        row(' '),
        {...row('x')}..remove('id'),
      ], 'A'),
      isEmpty,
    );
  });
  test('canonical fingerprint is independent of map ordering', () {
    expect(
      CategoryTreePolicy.fingerprint({
        'id': 'x',
        'nested': {'b': 2, 'a': 1},
      }),
      CategoryTreePolicy.fingerprint({
        'nested': {'a': 1, 'b': 2},
        'id': 'x',
      }),
    );
  });
  test('fingerprint detects a changed parent or name', () {
    expect(
      CategoryTreePolicy.fingerprint(row('x')),
      isNot(CategoryTreePolicy.fingerprint(row('x', parent: 'p'))),
    );
    expect(
      CategoryTreePolicy.fingerprint(row('x')),
      isNot(
        CategoryTreePolicy.fingerprint({...row('x'), 'name_ar': 'Changed'}),
      ),
    );
  });
  test('root and same-scope ancestor chain are allowed by pure policy', () {
    CategoryTreePolicy.validateParent(
      rows: [],
      company: 'A',
      id: 'new',
      parent: null,
    );
    CategoryTreePolicy.validateParent(
      rows: [
        row('p', parent: 'g'),
        row('g'),
      ],
      company: 'A',
      id: 'new',
      parent: 'p',
    );
  });
  test('self parent is blocked', () {
    expect(
      () => CategoryTreePolicy.validateParent(
        rows: [row('x')],
        company: 'A',
        id: 'x',
        parent: 'x',
      ),
      throwsStateError,
    );
  });
  test('ancestor cycle back to edited record is blocked', () {
    expect(
      () => CategoryTreePolicy.validateParent(
        rows: [row('p', parent: 'x')],
        company: 'A',
        id: 'x',
        parent: 'p',
      ),
      throwsStateError,
    );
  });
  test('pre-existing ancestor cycle is blocked', () {
    expect(
      () => CategoryTreePolicy.validateParent(
        rows: [
          row('p', parent: 'g'),
          row('g', parent: 'p'),
        ],
        company: 'A',
        id: 'x',
        parent: 'p',
      ),
      throwsStateError,
    );
  });
  for (final entry in <String, List<Map<String, dynamic>>>{
    'missing': [],
    'foreign': [row('p', company: 'B')],
    'duplicate': [row('p'), row('p')],
    'unscoped': [
      {'id': 'p'},
    ],
    'alias conflict': [
      {...row('p'), 'parentId': 'g', 'parent_id': 'h'},
    ],
    'malformed parent': [
      {...row('p'), 'parent_id': 3},
    ],
    'pending': [
      {...row('p'), 'local_pending': true},
    ],
    'cloud origin': [
      {...row('p'), 'local_only': false},
    ],
  }.entries) {
    test('parent ${entry.key} cannot be adopted', () {
      expect(
        () => CategoryTreePolicy.validateParent(
          rows: entry.value,
          company: 'A',
          id: 'x',
          parent: 'p',
        ),
        throwsStateError,
      );
    });
  }
  test('child reference blocks deletion even without known ownership', () {
    expect(
      () => CategoryTreePolicy.requireUnreferenced('x', [
        {'parentId': 'x'},
      ], []),
      throwsStateError,
    );
  });
  for (final key in [
    'category_id',
    'categoryId',
    'category',
    'category_ids',
    'categoryIds',
    'categories',
  ]) {
    test('product $key reference blocks deletion', () {
      final dynamic value =
          ['category_ids', 'categoryIds', 'categories'].contains(key)
          ? [
              {'id': 'x'},
            ]
          : key == 'category'
          ? {'id': 'x'}
          : 'x';
      expect(
        () => CategoryTreePolicy.requireUnreferenced('x', [], [
          {key: value},
        ]),
        throwsStateError,
      );
    });
  }
  test(
    'unreferenced category pure validation does not alter unrelated rows',
    () {
      final products = [
        {'category_id': 'other'},
      ];
      CategoryTreePolicy.requireUnreferenced('x', [], products);
      expect(products.single['category_id'], 'other');
    },
  );
  final company = <String, dynamic>{
    'id': 'A',
    'local_only': true,
    'is_active': true,
  };
  test('existing catalog write scope is reused for current local actor', () {
    expect(
      CompanyCategoriesRepository.allowed(
        actor(),
        actor(),
        company,
        'A',
        'A',
        write: true,
      ),
      isTrue,
    );
  });
  test('permissions from a different company cannot authorize write', () {
    expect(
      CompanyCategoriesRepository.allowed(
        actor(company: 'B'),
        actor(company: 'B'),
        company,
        'A',
        'A',
        write: true,
      ),
      isFalse,
    );
  });
  test('revoked persisted catalog permission blocks cached session', () {
    expect(
      CompanyCategoriesRepository.allowed(
        actor(),
        actor(permission: false),
        company,
        'A',
        'A',
        write: true,
      ),
      isFalse,
    );
  });
  test('inactive or password-change actor blocks mutation', () {
    expect(
      CompanyCategoriesRepository.allowed(
        actor(),
        actor(active: false),
        company,
        'A',
        'A',
        write: true,
      ),
      isFalse,
    );
    expect(
      CompanyCategoriesRepository.allowed(
        actor(change: true),
        actor(),
        company,
        'A',
        'A',
        write: true,
      ),
      isFalse,
    );
  });
  test('selected company mismatch cannot authorize write', () {
    expect(
      CompanyCategoriesRepository.allowed(
        actor(),
        actor(),
        company,
        'A',
        'B',
        write: true,
      ),
      isFalse,
    );
  });
  test('cloud company is never given local mutation authority', () {
    expect(
      CompanyCategoriesRepository.allowed(
        actor(),
        actor(),
        {...company, 'local_only': false},
        'A',
        'A',
        write: true,
      ),
      isFalse,
    );
  });
  test('cloud session cannot mutate a local company', () {
    expect(
      CompanyCategoriesRepository.allowed(
        actor(local: false),
        actor(local: false),
        company,
        'A',
        'A',
        write: true,
      ),
      isFalse,
    );
  });
  test('missing actor or company identity mismatch fails closed', () {
    expect(
      CompanyCategoriesRepository.allowed(null, actor(), company, 'A', 'A'),
      isFalse,
    );
    expect(
      CompanyCategoriesRepository.allowed(
        actor(),
        actor(),
        {...company, 'id': 'B'},
        'A',
        'A',
      ),
      isFalse,
    );
  });
}
