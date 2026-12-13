part of 'company_business_backup_preview_test.dart';

void _registerRecoveryFileCases(
  LocalDatabase Function() currentDatabase,
  void Function(LocalDatabase) replaceDatabase,
  Future<T> Function<T>(Future<T> Function()) maintain,
  void Function(String, String, Object) put,
  String passphrase,
) {
  test('independent encrypted file restores business records into a fresh database', () async {
    var db = currentDatabase();
    final book = StockBook(LocalEntityStore(db));
    db.deleteEntity(StockBook.type, 'a:catalog_stock_move');
    db.deleteEntity(StockBook.journalType, 'a:catalog_journal_entry');
    seedDefaultChart(
      LocalEntityStore(db),
      companyId: 'a',
      functionalCurrency: 'YER',
    );
    put('warehouse', 'wa', {'id': 'wa', 'company_id': 'a'});
    put('product', 'pa', {'id': 'pa', 'warehouse_id': 'wa', 'company_id': 'a'});
    book.post(
      StockMove(
        id: 'independent-opening',
        companyId: 'a',
        warehouseId: 'wa',
        productId: 'pa',
        kind: StockMoveKind.receipt,
        quantity: 4,
        unitCost: 150,
        currency: 'YER',
        at: DateTime.utc(2026, 1, 1),
      ),
    );
    final wanted = book.trialBalance(companyId: 'a', currency: 'YER');
    expect(wanted[DefaultChart.codeInventoryMain], 600);
    const service = CompanyBusinessRecoveryFile();
    final encrypted = await maintain(() => service.export(db, 'a', passphrase));
    final fingerprint = service.encryptedFingerprint(encrypted);
    final original = db.entityRecord('order', 'a:order');
    db.close();
    db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    replaceDatabase(db);
    final newDevice = db.deviceId();
    Future<int> restore(String target, String digest) => maintain(
      () => service.importIntoEmptyDatabase(
        db,
        target,
        encrypted,
        passphrase,
        expectedFingerprint: digest,
        isCurrent: () => true,
      ),
    );
    final before = db.businessRevision;
    await expectLater(
      restore('b', fingerprint),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          'company_backup_company_mismatch',
        ),
      ),
    );
    await expectLater(
      restore('a', 'wrong'),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          'company_archive_fingerprint_mismatch',
        ),
      ),
    );
    expect(db.businessRevision, before);
    expect(await restore('a', fingerprint), greaterThan(4));
    final restored = StockBook(LocalEntityStore(db));
    expect(
      restored.availableQuantity(
        companyId: 'a',
        warehouseId: 'wa',
        productId: 'pa',
      ),
      4,
    );
    expect(restored.trialBalance(companyId: 'a', currency: 'YER'), wanted);
    expect(db.entityRecord('order', 'a:order'), original);
    expect(db.entityRecord('company', 'b'), isNull);
    expect(db.entityRecord('session_user', 'user'), isNull);
    expect(db.deviceId(), newDevice);
    expect(db.requiresRestoreReview, isTrue);
    final after = db.businessRevision;
    await expectLater(
      restore('a', fingerprint),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          'company_archive_destination_not_empty',
        ),
      ),
    );
    expect(db.businessRevision, after);
  });

  for (final (scenario, error) in [
    ('stock', 'company_archive_stock_dependency_missing'),
    ('media', 'company_archive_external_media_requires_review'),
    ('order', 'company_archive_transaction_dependency_missing'),
    ('invoice', 'company_archive_transaction_dependency_missing'),
    ('purchase-journal', 'company_archive_purchase_evidence_missing'),
    ('purchase-move', 'company_archive_purchase_evidence_missing'),
    ('purchase-return-source', 'company_archive_purchase_evidence_missing'),
  ]) {
    test('independent restore rejects $scenario dependency before writing', () async {
      var db = currentDatabase();
      // Remove the generic movement fixture so each test isolates its blocker.
      db.deleteEntity(StockBook.type, 'a:catalog_stock_move');
      if (scenario == 'stock') {
        put('warehouse', 'foreign', {'id': 'foreign', 'company_id': 'b'});
        put('product', 'pa', {'id': 'pa', 'company_id': 'a'});
        put(StockBook.type, 'movement', {
          'company_id': 'a',
          'warehouse_id': 'foreign',
          'product_id': 'pa',
        });
      } else if (scenario == 'media') {
        put('product', 'pa', {
          'id': 'pa',
          'company_id': 'a',
          'images': ['https://example.invalid/photo.png'],
        });
      } else if (scenario == 'order') {
        put('customer', 'foreign-customer', {'company_id': 'b'});
        put('order', 'needs-customer', {
          'company_id': 'a',
          'customer_id': 'foreign-customer',
        });
      } else if (scenario.startsWith('purchase-')) {
        const journal = 'purchase:a:example';
        final isReturn = scenario == 'purchase-return-source';
        if (scenario != 'purchase-journal') {
          put(StockBook.journalType, journal, {
            'id': journal,
            'company_id': 'a',
            'currency': 'YER',
            'total_debit': 200,
            'total_credit': 200,
          });
        }
        put(isReturn ? 'purchase_return' : 'purchase_invoice', 'a:example', {
          'id': 'example',
          'company_id': 'a',
          'posting_contract': 'functional_purchase_v2',
          if (isReturn) 'invoice_id': 'missing-original',
          'journal_id': journal,
          'journal_total_minor': 200,
          'functional_currency': 'YER',
          'lines': [
            {'stock_move_id': 'missing-move'},
          ],
        });
      } else {
        put('local_sales_invoice', 'a:missing-order', {
          'company_id': 'a',
          'order_id': 'missing-order',
        });
      }
      const service = CompanyBusinessRecoveryFile();
      final beforeExport = db.businessRevision;
      await expectLater(
        maintain(() => service.export(db, 'a', passphrase, portable: true)),
        throwsA(isA<StateError>().having((e) => e.message, 'message', error)),
      );
      expect(db.businessRevision, beforeExport);
      final encrypted = await maintain(
        () => service.export(db, 'a', passphrase),
      );
      final fingerprint = service.encryptedFingerprint(encrypted);
      db.close();
      db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      replaceDatabase(db);
      final before = db.createLocalBackupDocument()['tables'];
      await expectLater(
        maintain(
          () => service.importIntoEmptyDatabase(
            db,
            'a',
            encrypted,
            passphrase,
            expectedFingerprint: fingerprint,
            isCurrent: () => true,
          ),
        ),
        throwsA(isA<StateError>().having((e) => e.message, 'message', error)),
      );
      expect(db.createLocalBackupDocument()['tables'], before);
      expect(db.requiresRestoreReview, isFalse);
    });
  }

  test('saved encrypted file restores only the selected company', () async {
    final db = currentDatabase();
    final folder = await Directory.systemTemp.createTemp(
      'company-recovery-test-',
    );
    addTearDown(() => folder.delete(recursive: true));
    final file = File(
      '${folder.path}/fixture.${CompanyBusinessRecoveryFile.extension}',
    );
    const service = CompanyBusinessRecoveryFile();
    final encrypted = await maintain(() => service.export(db, 'a', passphrase));
    await file.writeAsBytes(encrypted, flush: true);
    final readback = await file.readAsBytes();
    await maintain(
      () => service.witnessSaved(
        db,
        'a',
        readback,
        passphrase,
        isCurrent: () => true,
      ),
    );
    final original = db.entityRecord('order', 'a:order');
    db.deleteEntity('order', 'a:order');
    final before = db.createLocalBackupDocument()['tables'];
    Future<int> recover(String company, String password, bool current) async {
      final bytes = await file.readAsBytes();
      return maintain(
        () => service.recover(
          db,
          company,
          bytes,
          password,
          isCurrent: () => current,
        ),
      );
    }

    await expectLater(recover('b', passphrase, true), throwsStateError);
    await expectLater(
      recover('a', 'different-fixture-password', true),
      throwsFormatException,
    );
    await expectLater(recover('a', passphrase, false), throwsStateError);
    expect(db.createLocalBackupDocument()['tables'], before);
    expect(await recover('a', passphrase, true), 1);
    expect(db.entityRecord('order', 'a:order'), original);
  });
}
