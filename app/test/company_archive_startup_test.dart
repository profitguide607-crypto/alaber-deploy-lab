import 'dart:typed_data';

import 'package:app/core/database/local_database.dart';
import 'package:app/features/account/company_archive_startup.dart';
import 'package:app/features/account/company_archive_media.dart';
import 'package:app/features/account/local_data_backup_service.dart';

import 'dart:convert';

import 'package:app/features/account/company_business_recovery_file.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  test('encrypted archive verifies embedded image and refuses a divergent manifest', () async {
    const file = CompanyBusinessRecoveryFile();
    const crypto = LocalDataBackupService();
    const password = 'archive-test-fixture-only';
    const image =
        'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aB1cAAAAASUVORK5CYII=';
    final src = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    final dst = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(src.close);
    addTearDown(dst.close);
    src.deviceId();
    src.upsertEntityRecord(
      entityType: 'company',
      entityId: 'fixture',
      version: 1,
      payload: {'id': 'fixture', 'local_only': true, 'logo_url': image},
    );
    final sl = src.beginMaintenance();
    final bytes = await src.runMaintenanceWork(
      sl,
      () => file.export(src, 'fixture', password),
    );
    src.endMaintenance(sl);
    final envelope = await crypto.decryptDocument(bytes, password);
    expect(envelope['format'], CompanyArchiveMedia.format);
    expect(
      (envelope['media'] as Map).values.single,
      base64Decode(image.split(',').last).length,
    );
    envelope['media'] = <String, int>{};
    final tampered = await crypto.encryptBytes(
      utf8.encode(jsonEncode(envelope)),
      password,
    );
    final dl = dst.beginMaintenance();
    try {
      Future<int> restore(List<int> data) => dst.runMaintenanceWork(
        dl,
        () => file.importIntoEmptyDatabase(
          dst,
          'fixture',
          data,
          password,
          expectedFingerprint: file.encryptedFingerprint(data),
          isCurrent: () => true,
        ),
      );
      await expectLater(restore(tampered), throwsFormatException);
      expect(dst.canImportIndependentCompanyArchive, isTrue);
      expect(await restore(bytes), 1);
      final restored = dst.entityRecord('company', 'fixture')!;
      expect(jsonDecode(restored['payload_json'] as String)['logo_url'], image);
    } finally {
      dst.endMaintenance(dl);
    }
  });
  testWidgets('operator clicks to recover before continuing startup', (
    tester,
  ) async {
    const service = CompanyBusinessRecoveryFile();
    const secret = 'fixture-only-archive-password';
    final src = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    final dst = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(src.close);
    addTearDown(dst.close);
    src.deviceId();
    src.upsertEntityRecord(
      entityType: 'company',
      entityId: 'fixture',
      version: 1,
      payload: {'id': 'fixture', 'local_only': true},
    );
    final bytes = (await tester.runAsync<Uint8List>(() async {
      final lease = src.beginMaintenance();
      try {
        return await src.runMaintenanceWork(
          lease,
          () => service.export(src, 'fixture', secret),
        );
      } finally {
        src.endMaintenance(lease);
      }
    }))!;
    var continued = false, flushes = 0, picks = 0;
    await tester.pumpWidget(
      CompanyArchiveStartup(
        database: dst,
        onContinue: () {
          continued = true;
        },
        pickFile: () async {
          picks++;
          return XFile.fromData(bytes, name: 'fixture.alabercompany');
        },
        flush: () async {
          flushes++;
          if (flushes == 1) throw StateError('fixture flush failure');
        },
      ),
    );
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'fixture');
    await tester.enterText(fields.at(1), service.encryptedFingerprint(bytes));
    await tester.enterText(fields.at(2), secret);
    await tester.runAsync(() async {
      await tester.tap(find.text('اختيار الملف واسترداده'));
      for (var i = 0; i < 250 && flushes == 0; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    await tester.pumpAndSettle();
    expect(flushes, 1);
    expect(continued, isFalse);
    expect(find.text('إعادة محاولة الحفظ'), findsOneWidget);
    expect(dst.entityRecord('company', 'fixture'), isNotNull);
    expect(dst.requiresRestoreReview, isTrue);
    await tester.tap(find.text('إعادة محاولة الحفظ'));
    await tester.pumpAndSettle();
    expect(flushes, 2);
    expect(picks, 1);
    expect(continued, isTrue);
  });
}
