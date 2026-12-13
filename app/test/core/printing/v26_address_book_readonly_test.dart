import 'dart:convert';
import 'dart:io';

import 'package:app/core/database/local_entity_store.dart';
import 'package:app/features/cart/local_address_book_view.dart';
import 'package:app/features/cart/checkout_saved_address_picker.dart';
import 'package:app/features/cart/commerce_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Inert projection inputs only. No DB, orders, invoices or ledger writes.
Map<String, dynamic> record(
  String scope, {
  String id = 'view-only-address',
  String owner = 'actor-a',
  String? company,
  bool deleted = false,
}) => {
  'entity_id': LocalEntityStore.scopedId(scope, id),
  'deleted': deleted ? 1 : 0,
  'payload_json': jsonEncode({
    'id': id,
    'owner_account_id': owner,
    'company_id': ?company,
    'recipient': 'Projection',
    'city': 'City',
    'address_line': 'Address',
    'phone': '',
    'country_code': 'YE',
  }),
};

void main() {
  const legacy = 'account=actor-a;company=company-a;warehouse=warehouse-a';
  List<LocalAddressBookEntry> view(List<Map<String, dynamic>> rows) =>
      localAddressBookView(rows, actor: 'actor-a', company: 'company-a');
  test(
    'legacy address remains available in another warehouse without writes',
    () {
      final rows = [record(legacy)];
      final original = jsonEncode(rows);
      expect(view(rows).single.scope, legacy);
      expect(jsonEncode(rows), original);
    },
  );
  test('other account and other company remain excluded', () {
    expect(
      view([
        record(
          'account=actor-b;company=company-a;warehouse=w',
          owner: 'actor-b',
        ),
        record('account=actor-a;company=company-b;warehouse=w'),
        record(localAddressBookScope('actor-b', 'company-a'), owner: 'actor-b'),
      ]),
      isEmpty,
    );
  });
  test('missing or mismatched payload owner fails closed', () {
    final missing = record(legacy);
    missing['payload_json'] = jsonEncode({'id': 'view-only-address'});
    expect(view([missing, record(legacy, owner: 'actor-b')]), isEmpty);
  });
  test('canonical tombstone never resurrects a legacy address', () {
    expect(
      view([
        record(legacy),
        record(localAddressBookScope('actor-a', 'company-a'), deleted: true),
      ]),
      isEmpty,
    );
  });
  test('ambiguous legacy ids are not merged or guessed', () {
    expect(
      view([
        record(legacy),
        record('account=actor-a;company=company-a;warehouse=warehouse-b'),
      ]),
      isEmpty,
    );
  });
  test('canonical row has priority and immutable projection', () {
    final rows = view([
      record(legacy),
      record(localAddressBookScope('actor-a', 'company-a')),
    ]);
    expect(rows.single.scope, localAddressBookScope('actor-a', 'company-a'));
    expect(
      () => rows.single.payload['recipient'] = 'change',
      throwsUnsupportedError,
    );
  });
  test('malformed keys or payloads cannot expose rows', () {
    final bad = record(legacy)..['payload_json'] = '{bad';
    expect(
      view([
        bad,
        {...record(legacy), 'entity_id': 'unscoped'},
      ]),
      isEmpty,
    );
  });
  test('scope separator injection does not read legacy rows', () {
    expect(
      localAddressBookView(
        [record(legacy)],
        actor: 'actor-a;company=x',
        company: 'company-a',
      ),
      isEmpty,
    );
    expect(
      localAddressBookScope('a;b', 'c'),
      isNot(localAddressBookScope('a', 'b;c')),
    );
  });
  testWidgets('empty saved address book is explanatory, not a dead dropdown', (
    tester,
  ) async {
    var clicked = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CheckoutSavedAddressPicker(
            addresses: const [],
            selected: null,
            online: false,
            enabled: true,
            onSelected: (_) {},
            onManageAddresses: () => clicked++,
          ),
        ),
      ),
    );
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);
    expect(
      find.byKey(const ValueKey('checkout-no-saved-addresses')),
      findsOneWidget,
    );
    await tester.tap(find.byType(TextButton));
    expect(clicked, 1);
  });
  testWidgets('existing address can be selected through the actual dropdown', (
    tester,
  ) async {
    CustomerAddress? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CheckoutSavedAddressPicker(
            addresses: const [
              CustomerAddress(
                id: 'view-only-address',
                recipient: 'Projection',
                city: 'City',
                addressLine: 'Address',
                phone: '',
                countryCode: 'YE',
              ),
            ],
            selected: null,
            online: false,
            enabled: true,
            onSelected: (v) => selected = v,
          ),
        ),
      ),
    );
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Projection · City').last);
    await tester.pumpAndSettle();
    expect(selected?.id, 'view-only-address');
  });
  test(
    'address fix retains remote scope and does not alter commercial scopes',
    () {
      final commands = File('lib/features/cart/commerce_address_commands.dart')
          .readAsStringSync()
          .replaceAll(RegExp(r'\s+'), ' ');
      expect(
        commands,
        contains(
          '_usesLocalCommerce ? _localAddressScope(local) : _scope(local)',
        ),
      );
      expect(commands, contains('scope: scope'));
      final source = File('lib/features/cart/local_address_book_view.dart')
          .readAsStringSync();
      for (final forbidden in [
        'upsertEntityRecord',
        '.put(',
        '.remove(',
        'deleteEntity',
      ]) {
        expect(source, isNot(contains(forbidden)));
      }
    },
  );
}
