import 'dart:convert';
import 'dart:io';

import 'package:app/features/account/company_business_recovery_file.dart';

import 'dart:typed_data';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/features/accounting/default_chart_of_accounts.dart';
import 'package:app/features/catalog/engine/catalog_stock.dart';
import 'package:app/features/account/local_data_backup_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

part 'company_business_backup_file_cases.dart';

void main() {
  late LocalDatabase db;
  const passphrase = 'fixture-only-archive-password';
  const crypto = LocalDataBackupService();
  Future<T> maintain<T>(Future<T> Function() action) async {
    final lease = db.beginMaintenance();
    try {
      return await db.runMaintenanceWork(lease, action);
    } finally {
      db.endMaintenance(lease);
    }
  }

  void put(String type, String id, Object payload) => db.upsertEntityRecord(
    entityType: type,
    entityId: id,
    version: 1,
    payload: payload,
  );

  setUp(() {
    db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    db.deviceId();
    for (final company in ['a', 'b']) {
      put('company', company, {'id': company, 'local_only': true});
      for (final type in [
        'order',
        'catalog_stock_move',
        'catalog_journal_entry',
      ]) {
        put(type, '$company:$type', {
          'company_id': company,
          'memo': 'marker-$company',
        });
      }
    }
    put('session_user', 'user', {'credential': 'user-secret-marker'});
    put('order', 'conflict', {'company_id': 'a', 'companyId': 'b'});
    put('order', 'nested', {
      'company_id': 'a',
      'lines': [
        {'_company': 'b'},
      ],
    });
  });
  tearDown(() => db.close());

  test(
    'encrypted preview covers selected records only and verifies exact parity',
    () async {
      final source = await maintain(
        () async => db.createCompanyBusinessBackupPreview('a'),
      );
      final encrypted = await crypto.encryptBytes(
        Uint8List.fromList(utf8.encode(jsonEncode(source))),
        passphrase,
      );
      final decoded = await crypto.decryptDocument(encrypted, passphrase);
      expect(jsonEncode(decoded), isNot(contains('marker-b')));
      expect(jsonEncode(decoded), isNot(contains('user-secret-marker')));
      final ids = (decoded['rows'] as List).map((row) => row['entity_id']);
      expect(
        ids,
        unorderedEquals([
          'a',
          'a:order',
          'a:catalog_stock_move',
          'a:catalog_journal_entry',
        ]),
      );
      expect(
        await maintain(
          () async => db.verifyCompanyBusinessBackupPreview('a', decoded),
        ),
        4,
      );
      final before = db.createLocalBackupDocument()['tables'];
      await expectLater(
        maintain(
          () async => db.verifyCompanyBusinessBackupPreview('b', decoded),
        ),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            'company_backup_company_mismatch',
          ),
        ),
      );
      expect(db.createLocalBackupDocument()['tables'], before);
    },
  );

  test(
    'recovers missing rows atomically without replacing other data',
    () async {
      final doc = await maintain(
        () async => db.createCompanyBusinessBackupPreview('a'),
      );
      await maintain(() async => db.witnessCompanyBusinessBackup('a', doc));
      final original = db.entityRecord('order', 'a:order');
      final other = db.entityRecord('order', 'b:order');
      db.deleteEntity('order', 'a:order');
      final before = db.businessRevision;
      await expectLater(
        maintain(() async => db.recoverMissingCompanyBusinessRows('b', doc)),
        throwsStateError,
      );
      expect(db.businessRevision, before);
      expect(db.entityRecord('order', 'a:order'), isNull);
      expect(
        await maintain(
          () async => db.recoverMissingCompanyBusinessRows('a', doc),
        ),
        1,
      );
      expect(db.entityRecord('order', 'a:order'), original);
      expect(db.entityRecord('order', 'b:order'), other);
      expect(db.requiresRestoreReview, isTrue);
      expect(
        await maintain(
          () async => db.recoverMissingCompanyBusinessRows('a', doc),
        ),
        0,
      );
    },
  );

  test(
    'rejects missing-row recovery without the original archive witness',
    () async {
      final doc = await maintain(
        () async => db.createCompanyBusinessBackupPreview('a'),
      );
      db.deleteEntity('order', 'a:order');
      await expectLater(
        maintain(() async => db.recoverMissingCompanyBusinessRows('a', doc)),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            'company_backup_unverified_source',
          ),
        ),
      );
      expect(db.entityRecord('order', 'a:order'), isNull);
      expect(db.requiresRestoreReview, isFalse);
    },
  );

  test('recovered opening stock agrees with the trial balance', () async {
    db.deleteEntity(StockBook.type, 'a:catalog_stock_move');
    db.deleteEntity(StockBook.journalType, 'a:catalog_journal_entry');
    final store = LocalEntityStore(db);
    seedDefaultChart(store, companyId: 'a', functionalCurrency: 'YER');
    put('warehouse', 'w', {'id': 'w', 'company_id': 'a'});
    put('product', 'p', {'id': 'p', 'company_id': 'a', 'warehouse_id': 'w'});
    final book = StockBook(store);
    book.post(
      StockMove(
        id: 'opening-a',
        companyId: 'a',
        warehouseId: 'w',
        productId: 'p',
        kind: StockMoveKind.receipt,
        quantity: 5,
        unitCost: 120,
        currency: 'YER',
        at: DateTime.utc(2026, 1, 1),
      ),
    );
    int quantity() => book.availableQuantity(
      companyId: 'a',
      warehouseId: 'w',
      productId: 'p',
    );
    Map<String, int> balances() =>
        book.trialBalance(companyId: 'a', currency: 'YER');
    expect(quantity(), 5);
    final balance = balances();
    expect(balance[DefaultChart.codeInventoryMain], 600);
    final doc = await maintain(
      () async => db.createCompanyBusinessBackupPreview('a'),
    );
    await maintain(() async => db.witnessCompanyBusinessBackup('a', doc));
    db.deleteEntity(StockBook.type, 'opening-a');
    db.deleteEntity(StockBook.journalType, 'stock-opening-a');
    expect(quantity(), 0);
    expect(
      await maintain(
        () async => db.recoverMissingCompanyBusinessRows('a', doc),
      ),
      2,
    );
    expect(quantity(), 5);
    expect(balances(), balance);
    book.reconcileInventory(
      companyId: 'a',
      currency: 'YER',
      inventoryAccount: DefaultChart.codeInventoryMain,
    );
  });

  test('witnessed archive restores a physically missing company row after reopening SQLite', () async {
    final directory = await Directory.systemTemp.createTemp('company-reopen-');
    addTearDown(() => directory.delete(recursive: true));
    final path = '${directory.path}/workspace.sqlite';
    db.close();
    db = LocalDatabase.inMemoryForTest(sqlite3.open(path));
    db.deviceId();
    put('company', 'a', {'id': 'a', 'local_only': true});
    put('company', 'b', {'id': 'b', 'local_only': true});
    put('order', 'a:order', {'company_id': 'a', 'balance_minor': 600});
    put('order', 'b:order', {'company_id': 'b', 'balance_minor': 800});
    final expected = db.entityRecord('order', 'a:order');
    final untouched = db.entityRecord('order', 'b:order');
    const service = CompanyBusinessRecoveryFile();
    final file = File('${directory.path}/saved.alabercompany');
    await file.writeAsBytes(
      await maintain(() => service.export(db, 'a', passphrase)),
      flush: true,
    );
    final bytes = await file.readAsBytes();
    await maintain(
      () => service.witnessSaved(
        db,
        'a',
        bytes,
        passphrase,
        isCurrent: () => true,
      ),
    );
    db.deleteEntity('order', 'a:order');
    db.deleteEntity('company', 'a');
    db.close();
    db = LocalDatabase.inMemoryForTest(sqlite3.open(path));
    Future<int> recover(String company) => maintain(
      () => service.recover(
        db,
        company,
        bytes,
        passphrase,
        isCurrent: () => true,
      ),
    );
    final revision = db.businessRevision;
    await expectLater(
      recover('b'),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          'company_backup_company_mismatch',
        ),
      ),
    );
    expect(db.businessRevision, revision);
    expect(db.entityRecord('company', 'a'), isNull);
    expect(db.missingWitnessedCompanyIds(), ['a']);
    expect(await recover('a'), 2);
    expect(db.missingWitnessedCompanyIds(), isEmpty);
    expect(db.entityRecord('company', 'a'), isNotNull);
    expect(db.entityRecord('order', 'a:order'), expected);
    expect(db.entityRecord('order', 'b:order'), untouched);
    expect(db.requiresRestoreReview, isTrue);
    db.close();
    db = LocalDatabase.inMemoryForTest(sqlite3.open(path));
    expect(db.entityRecord('order', 'a:order'), expected);
    expect(db.requiresRestoreReview, isTrue);
  });

  test('fresh SQLite does not inherit archive recovery authority', () async {
    final document = await maintain(
      () async => db.createCompanyBusinessBackupPreview('a'),
    );
    await maintain(() async => db.witnessCompanyBusinessBackup('a', document));
    db.close();
    db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    db.deviceId();
    final before = db.businessRevision;
    expect(db.missingWitnessedCompanyIds(), isEmpty);
    await expectLater(
      maintain(() async => db.recoverMissingCompanyBusinessRows('a', document)),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          'company_backup_device_mismatch',
        ),
      ),
    );
    expect(db.entityRecord('company', 'a'), isNull);
    expect(db.businessRevision, before);
    expect(db.requiresRestoreReview, isFalse);
  });

  _registerRecoveryFileCases(
    () => db,
    (next) => db = next,
    maintain,
    put,
    passphrase,
  );

  test(
    'v2 scopes additional fiscal, supplier, refund and delivery rows',
    () async {
      const types = [
        'delivery_category',
        'company_accounting_policy',
        'supplier_partner',
        'local_refund_request',
        'local_refund_event',
        'local_fiscal_close',
        'local_fiscal_opening',
        'local_fiscal_period',
      ];
      for (final type in types) {
        put(type, 'a:$type', {'company_id': 'a'});
        put(type, 'b:$type', {'company_id': 'b'});
      }
      final doc = await maintain(
        () async => db.createCompanyBusinessBackupPreview('a'),
      );
      expect(doc['format'], 'alaber-company-business-recovery-v2');
      final rows = doc['rows'] as List;
      for (final type in types) {
        expect(
          rows
              .where((r) => r['entity_type'] == type)
              .map((r) => r['entity_id']),
          ['a:$type'],
        );
      }
      await maintain(() async => db.witnessCompanyBusinessBackup('a', doc));
      final other = {
        for (final type in types) type: db.entityRecord(type, 'b:$type'),
      };
      for (final type in types) {
        db.deleteEntity(type, 'a:$type');
      }
      expect(
        await maintain(
          () async => db.recoverMissingCompanyBusinessRows('a', doc),
        ),
        types.length,
      );
      for (final type in types) {
        expect(db.entityRecord(type, 'b:$type'), other[type]);
      }
    },
  );

  test('legacy verifier uses legacy scope and refuses rows from v2', () async {
    final source = await maintain(
      () async => db.createCompanyBusinessBackupPreview('a'),
    );
    put('delivery_category', 'a:delivery', {'company_id': 'a'});
    final legacy = {...source, 'format': 'alaber-company-business-preview-v1'};
    expect(
      await maintain(
        () async => db.verifyCompanyBusinessBackupPreview('a', legacy),
      ),
      4,
    );
    final v2 = await maintain(
      () async => db.createCompanyBusinessBackupPreview('a'),
    );
    await expectLater(
      maintain(
        () async => db.verifyCompanyBusinessBackupPreview('a', {
          ...v2,
          'format': legacy['format'],
        }),
      ),
      throwsFormatException,
    );
  });

  test('divergent financial rows prevent any recovery', () async {
    final doc = await maintain(
      () async => db.createCompanyBusinessBackupPreview('a'),
    );
    await maintain(() async => db.witnessCompanyBusinessBackup('a', doc));
    db.deleteEntity('order', 'a:order');
    put('catalog_journal_entry', 'a:catalog_journal_entry', {
      'company_id': 'a',
      'memo': 'changed',
    });
    final before = db.createLocalBackupDocument()['tables'];
    await expectLater(
      maintain(() async => db.recoverMissingCompanyBusinessRows('a', doc)),
      throwsStateError,
    );
    expect(db.createLocalBackupDocument()['tables'], before);
    expect(db.requiresRestoreReview, isFalse);
  });

  test(
    'rejects changed amounts and pending operations without writing',
    () async {
      final source = await maintain(
        () async => db.createCompanyBusinessBackupPreview('a'),
      );
      final decoded = jsonDecode(jsonEncode(source)) as Map<String, dynamic>;
      final order = (decoded['rows'] as List).singleWhere(
        (row) => row['entity_type'] == 'order',
      );
      order['payload_json'] = '{"company_id":"a","balance_minor":77}';
      final before = db.createLocalBackupDocument()['tables'];
      await expectLater(
        maintain(
          () async => db.verifyCompanyBusinessBackupPreview('a', decoded),
        ),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            'company_backup_aggregate_review_required',
          ),
        ),
      );
      expect(db.createLocalBackupDocument()['tables'], before);
      db.enqueueSyncOperation(
        operationId: 'op',
        entityType: 'order',
        entityId: 'a:order',
        operation: 'update',
        payload: {},
        requestHash: 'fixture',
      );
      await expectLater(
        maintain(() async => db.createCompanyBusinessBackupPreview('a')),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            'company_backup_sync_requires_review',
          ),
        ),
      );
    },
  );
}
