import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/core/localization/app_strings.dart';

void main() {
  const ar = AppStrings(Locale('ar'));
  const en = AppStrings(Locale('en'));

  test('six backup guard strings exist in AR and EN and differ', () {
    final pairs = <String, List<String>>{
      'needs_maintenance': [ar.backupNeedsMaintenance, en.backupNeedsMaintenance],
      'needs_server_review': [
        ar.backupNeedsServerReview,
        en.backupNeedsServerReview,
      ],
      'wrong_device': [ar.backupWrongDevice, en.backupWrongDevice],
      'wrong_company': [ar.backupWrongCompany, en.backupWrongCompany],
      'invalid_file': [ar.backupInvalidFile, en.backupInvalidFile],
      'restore_failed': [ar.backupRestoreFailed, en.backupRestoreFailed],
    };
    pairs.forEach((name, v) {
      expect(v[0].trim(), isNotEmpty, reason: 'AR empty: $name');
      expect(v[1].trim(), isNotEmpty, reason: 'EN empty: $name');
      expect(v[0], isNot(equals(v[1])), reason: 'AR==EN: $name');
    });
  });

  test('each guard code maps to its own translated string', () {
    expect(ar.backupGuardText('company_backup_maintenance_required'),
        ar.backupNeedsMaintenance);
    expect(en.backupGuardText('company_backup_maintenance_required'),
        en.backupNeedsMaintenance);
    expect(ar.backupGuardText('company_backup_sync_requires_review'),
        ar.backupNeedsServerReview);
    expect(en.backupGuardText('company_backup_sync_requires_review'),
        en.backupNeedsServerReview);
    expect(ar.backupGuardText('company_backup_device_mismatch'),
        ar.backupWrongDevice);
    expect(en.backupGuardText('company_backup_device_mismatch'),
        en.backupWrongDevice);
    expect(ar.backupGuardText('company_backup_company_mismatch'),
        ar.backupWrongCompany);
    expect(en.backupGuardText('company_backup_company_mismatch'),
        en.backupWrongCompany);
    expect(ar.backupGuardText('archive_size'), ar.backupInvalidFile);
    expect(en.backupGuardText('FormatException: bad archive'),
        en.backupInvalidFile);
    expect(ar.backupGuardText(null), ar.backupRestoreFailed);
  });
}
