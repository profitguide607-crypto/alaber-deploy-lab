import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/core/local_offline/local_offline_seed.dart';
import 'package:app/features/account/company_business_recovery_file.dart';
import 'package:app/features/accounting/default_chart_of_accounts.dart';
import 'package:app/features/catalog/engine/catalog_stock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

const _logo =
    'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aB1cAAAAASUVORK5CYII=';

Future<T> _maintenance<T>(LocalDatabase db, Future<T> Function() work) async {
  final lease = db.beginMaintenance();
  try {
    return await db.runMaintenanceWork(lease, work);
  } finally {
    db.endMaintenance(lease);
  }
}

void main() {
  test('each encrypted fixture restores its graph, balances and images after reopening SQLite', () async {
    final dir = await Directory.systemTemp.createTemp('alaber-archive-matrix-');
    addTearDown(() => dir.delete(recursive: true));
    final sampleOutput = Platform.environment['ALABER_TEST_SAMPLE_OUTPUT'];
    if (sampleOutput != null) {
      await Directory(sampleOutput).create(recursive: true);
    }
    final random = Random.secure();
    final manifest = StringBuffer(
      'Synthetic test data only. No production passwords or records.\n',
    );
    final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(db.close);
    db.deviceId();
    final store = LocalEntityStore(db);
    final book = StockBook(store);
    const service = CompanyBusinessRecoveryFile();
    const ids = ['qa-r60-a', 'qa-r60-b'];
    void put(String type, String id, Map<String, dynamic> payload) =>
        store.put(type: type, id: id, payload: payload);
    for (final (index, id) in ids.indexed) {
      put('company', id, {
        'id': id,
        'name_ar': 'شركة اختبار ${index + 1}',
        'local_only': true,
        'functional_currency': 'YER',
      });
      put('company_profile', id, {'company_id': id, 'logo_url': _logo});
      put('warehouse', '$id:warehouse', {
        'id': '$id:warehouse',
        'company_id': id,
      });
      put('product', '$id:product', {
        'id': '$id:product',
        'warehouse_id': '$id:warehouse',
        'company_id': id,
        'image_url': _logo,
      });
      put('customer', '$id:customer', {'id': '$id:customer', 'company_id': id});
      put('order', '$id:order', {
        'id': '$id:order',
        'company_id': id,
        'warehouse_id': '$id:warehouse',
        'customer_id': '$id:customer',
        'currency': 'YER',
        'total_minor': 12000 + index,
        'lines': [
          {'product_id': '$id:product', 'quantity': 1},
        ],
      });
      put('local_sales_invoice', '$id:invoice', {
        'id': '$id:invoice',
        'order_id': '$id:order',
        'company_id': id,
        'warehouse_id': '$id:warehouse',
        'customer_id': '$id:customer',
        'currency': 'YER',
        'total_minor': 12000 + index,
        'items': [
          {'product_id': '$id:product', 'quantity': 1},
        ],
      });
      seedDefaultChart(store, companyId: id, functionalCurrency: 'YER');
      const contract = 'functional_purchase_v2';
      for (final (doc, isReturn, amount) in [
        ('purchase', false, 300),
        ('return', true, 150),
      ]) {
        final journalId = '$id:$doc:journal';
        final moveId = '$id:$doc:move';
        put(StockBook.journalType, journalId, {
          'id': journalId,
          'company_id': id,
          'currency': 'YER',
          'total_debit': amount,
          'total_credit': amount,
          'booked_at': '2026-01-02T00:00:00Z',
          'lines': [
            {
              'account': DefaultChart.codeInventoryMain,
              'debit': isReturn ? 0 : amount,
              'credit': isReturn ? amount : 0,
            },
            {
              'account': DefaultChart.codeSupplier1,
              'debit': isReturn ? amount : 0,
              'credit': isReturn ? 0 : amount,
            },
          ],
        });
        final line = {
          'product_id': '$id:product',
          'warehouse_id': '$id:warehouse',
          'quantity': isReturn ? 1 : 2,
        };
        put(StockBook.type, moveId, {
          ...line,
          'id': moveId,
          'company_id': id,
          'document_journal_id': journalId,
          'posting_contract': contract,
          'currency': 'YER',
          'kind': isReturn ? 'issue' : 'receipt',
          'signed_qty': isReturn ? -1 : 2,
          'unit_cost': 150,
          'total_cost_minor': amount,
          'at': '2026-01-02T00:00:00Z',
        });
        put(isReturn ? 'purchase_return' : 'purchase_invoice', '$id:$doc', {
          'id': doc,
          'company_id': id,
          'supplier_id': '$id:supplier',
          if (isReturn) 'invoice_id': 'purchase',
          'journal_id': journalId,
          'journal_total_minor': amount,
          'functional_currency': 'YER',
          'posting_contract': contract,
          'lines': [
            {...line, 'stock_move_id': moveId, 'inventory_base_minor': amount},
          ],
        });
      }
      book.post(
        StockMove(
          id: '$id:opening',
          companyId: id,
          warehouseId: '$id:warehouse',
          productId: '$id:product',
          kind: StockMoveKind.receipt,
          quantity: 4 + index,
          unitCost: 150,
          currency: 'YER',
          at: DateTime.utc(2026, 1, 1),
        ),
      );
    }
    final before = jsonEncode(db.createLocalBackupDocument()['tables']);
    for (final (index, id) in ids.indexed) {
      final other = ids[1 - index];
      final password = base64UrlEncode(
        List.generate(24, (_) => random.nextInt(256)),
      );
      final bytes = await _maintenance(
        db,
        () => service.export(db, id, password, portable: true),
      );
      final archive = await File('${dir.path}/$id.alabercompany')
          .writeAsBytes(bytes, flush: true);
      final saved = await archive.readAsBytes();
      final sha = service.encryptedFingerprint(saved);
      final path = '${dir.path}/$id.sqlite';
      var target = LocalDatabase.inMemoryForTest(sqlite3.open(path));
      Future<int> restore(LocalDatabase target, String company) => _maintenance(
        target,
        () => service.importIntoEmptyDatabase(
          target,
          company,
          saved,
          password,
          expectedFingerprint: sha,
          isCurrent: () => true,
        ),
      );
      try {
        await expectLater(
          restore(target, other),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              'company_backup_company_mismatch',
            ),
          ),
        );
        expect(target.canImportIndependentCompanyArchive, isTrue);
        expect(await restore(target, id), greaterThan(6));
        target.close();
        target = LocalDatabase.inMemoryForTest(sqlite3.open(path));
        expect(target.independentlyRestoredCompanyId, id);
        Object businessRows() {
          final tables = target.createLocalBackupDocument()['tables'] as Map;
          return (tables['entity_records'] as List)
              .where(
                (row) => !{
                  'session_user',
                  'currency',
                }.contains((row as Map)['entity_type']),
              )
              .toList();
        }

        final beforeStartup = businessRows();
        await seedLocalReviewDatabase(target);
        await seedLocalReviewDatabase(target);
        expect(businessRows(), beforeStartup);
        expect(target.entityRecord('company', defaultAdminCompanyId), isNull);
        expect(
          target.entityRecord('warehouse', '$defaultAdminCompanyId:main'),
          isNull,
        );
        final recovered = LocalEntityStore(target);
        final owner = recovered.get('session_user', defaultAdminUserId)!;
        expect(
          (owner['companyRoles'] as List).map(
            (row) => (row as Map)['companyId'],
          ),
          [id],
        );
        final after = StockBook(recovered);
        for (final (type, key) in [
          ('order', '$id:order'),
          ('local_sales_invoice', '$id:invoice'),
          ('purchase_invoice', '$id:purchase'),
          ('purchase_return', '$id:return'),
          (StockBook.journalType, '$id:purchase:journal'),
          (StockBook.type, '$id:return:move'),
          ('warehouse', '$id:warehouse'),
          ('product', '$id:product'),
          ('customer', '$id:customer'),
          ('company_profile', id),
          (StockBook.type, '$id:opening'),
        ]) {
          expect(target.entityRecord(type, key), db.entityRecord(type, key));
        }
        expect(recovered.get('company_profile', id)?['logo_url'], _logo);
        expect(
          after.availableQuantity(
            companyId: id,
            warehouseId: '$id:warehouse',
            productId: '$id:product',
          ),
          5 + index,
        );
        final balance = after.trialBalance(companyId: id, currency: 'YER');
        expect(balance, book.trialBalance(companyId: id, currency: 'YER'));
        expect(balance[DefaultChart.codeInventoryMain], (5 + index) * 150);
        expect(target.entityRecord('company', other), isNull);
        expect(target.entityRecord('order', '$other:order'), isNull);
        expect(target.requiresRestoreReview, isTrue);
      } finally {
        target.close();
      }
      await expectLater(
        restore(db, id),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            'company_archive_destination_not_empty',
          ),
        ),
      );
      expect(jsonEncode(db.createLocalBackupDocument()['tables']), before);
      manifest.writeln(
        '\nCompany ID: $id\nFile: $id.alabercompany\nPassword: $password\nSHA-256: $sha',
      );
      if (sampleOutput != null) {
        await archive.copy('$sampleOutput/$id.alabercompany');
      }
    }
    if (sampleOutput != null) {
      await File('$sampleOutput/PASSWORDS.txt')
          .writeAsString(manifest.toString(), flush: true);
    }
  });
}
