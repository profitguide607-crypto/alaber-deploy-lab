import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;

import '../../core/database/local_database.dart';
import 'company_archive_media.dart';
import 'local_data_backup_service.dart';

/// File boundary for same-install recovery of missing, previously witnessed
/// rows. Not a portable or complete workspace backup.
class CompanyBusinessRecoveryFile {
  const CompanyBusinessRecoveryFile();

  static const extension = 'alabercompany';
  static const maxFileBytes = LocalDataBackupService.maxArchiveBytes;
  static const _crypto = LocalDataBackupService();

  Future<Uint8List> export(
    LocalDatabase db,
    String company,
    String password, {
    bool portable = false,
  }) async {
    final document = db.createCompanyBusinessBackupPreview(
      company,
      portable: portable,
    );
    final bytes = await _crypto.encryptBytes(
      Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'format': CompanyArchiveMedia.format,
            'business': document,
            'media': CompanyArchiveMedia.manifest(document),
          }),
        ),
      ),
      password,
    );
    if (bytes.length > maxFileBytes) {
      throw const FormatException('company_recovery_file_too_large');
    }
    return bytes;
  }

  /// Only witness bytes read back from a saved file, never a download callback.
  Future<void> witnessSaved(
    LocalDatabase db,
    String company,
    List<int> bytes,
    String password, {
    required bool Function() isCurrent,
  }) async {
    final doc = CompanyArchiveMedia.unwrap(
      await _crypto.decryptDocument(bytes, password),
    );
    if (!isCurrent()) throw StateError('company_recovery_context_changed');
    db.witnessCompanyBusinessBackup(company, doc);
  }

  String encryptedFingerprint(List<int> bytes) =>
      sha256.convert(bytes).toString();

  /// Disaster-recovery backend. The expected company and fingerprint must be
  /// supplied independently of the archive by the recovery operator.
  Future<int> importIntoEmptyDatabase(
    LocalDatabase db,
    String expectedCompany,
    List<int> encrypted,
    String password, {
    required String expectedFingerprint,
    required bool Function() isCurrent,
  }) async {
    if (encrypted.isEmpty || encrypted.length > maxFileBytes) {
      throw const FormatException('company_archive_size');
    }
    final bytes = Uint8List.fromList(encrypted);
    if (encryptedFingerprint(bytes) != expectedFingerprint) {
      throw StateError('company_archive_fingerprint_mismatch');
    }
    final doc = CompanyArchiveMedia.unwrap(
      await _crypto.decryptDocument(bytes, password),
    );
    if (!isCurrent()) throw StateError('company_recovery_context_changed');
    return db.importCompanyBusinessArchiveIntoEmptyDatabase(
      expectedCompany,
      doc,
    );
  }

  Future<int> recover(
    LocalDatabase db,
    String company,
    List<int> bytes,
    String password, {
    required bool Function() isCurrent,
  }) async {
    final doc = CompanyArchiveMedia.unwrap(
      await _crypto.decryptDocument(bytes, password),
    );
    if (!isCurrent()) throw StateError('company_recovery_context_changed');
    return db.recoverMissingCompanyBusinessRows(company, doc);
  }
}
