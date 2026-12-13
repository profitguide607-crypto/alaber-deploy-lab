import 'dart:convert';

import 'package:app/core/database/local_database.dart';
import 'package:app/features/account/local_data_backup_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  test('encrypted backup round-trips without exposing business text', () async {
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(database.close);
    database.upsertEntityRecord(
      entityType: 'customer',
      entityId: 'customer-1',
      version: 1,
      payload: const {'id': 'customer-1', 'name': 'Confidential Name'},
    );
    const service = LocalDataBackupService();
    const password = 'correct-horse-battery-staple';

    final encrypted = await service.encryptDatabase(database, password);
    expect(utf8.decode(encrypted), isNot(contains('Confidential Name')));
    expect(utf8.decode(encrypted), contains('AES-256-GCM'));
    final document = await service.decryptDocument(encrypted, password);
    expect(database.inspectLocalBackupDocument(document)['entity_records'], 1);
    expect(
      () => service.decryptDocument(encrypted, 'different-password-value'),
      throwsA(isA<FormatException>()),
    );
  });

  test('encryption rejects short passphrases and oversized archives', () async {
    final database = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(database.close);
    const service = LocalDataBackupService();
    await expectLater(
      service.encryptDatabase(database, 'short'),
      throwsA(isA<FormatException>()),
    );
    await expectLater(
      service.decryptDocument(
        List<int>.filled(LocalDataBackupService.maxArchiveBytes + 1, 0),
        'long-enough-passphrase',
      ),
      throwsA(isA<FormatException>()),
    );
  });
}
