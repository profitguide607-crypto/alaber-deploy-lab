import '../../core/widgets/header_tools.dart';
import 'local_operation_review_service.dart';

import 'dart:convert';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform, kIsWeb, listEquals;

import 'backup_passphrase_dialog.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart' as share;

import '../../core/database/local_database.dart';
import '../../core/local_offline/local_offline_seed.dart';
import '../../core/session/session_providers.dart';
import 'local_data_backup_service.dart';
import 'company_profile_backup.dart';
import 'company_business_recovery_file.dart';
import 'company_profile_repository.dart';
import 'local_backup_secrets.dart';
import '../../core/session/session_storage.dart';
import 'backup_action_buttons.dart';
import 'sqlite_backup_bundle.dart';
import '../../core/database/local_database_factory.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/sync/sync_providers.dart';
import '../../core/networking/maintenance_network_gate.dart';
import '../../core/networking/native_host_provider.dart';
import '../../core/routing/app_preferences.dart';
import '../auth/auth_repository.dart';
import 'package:app/core/widgets/status_snack.dart';

part 'local_data_management_widgets.dart';
part 'local_data_management_actions.dart';
part 'company_profile_backup_actions.dart';
part 'company_business_recovery_actions.dart';
part 'local_data_restore_review_actions.dart';
part 'local_operation_review_actions.dart';

class LocalDataManagementScreen extends ConsumerStatefulWidget {
  const LocalDataManagementScreen({super.key});

  @override
  ConsumerState<LocalDataManagementScreen> createState() =>
      _LocalDataManagementScreenState();
}

class _LocalDataManagementScreenState
    extends ConsumerState<LocalDataManagementScreen> {
  bool _busy = false;
  final _backup = const LocalDataBackupService();
  int? _lastBackupRevision;
  String? _lastBackupDigest;

  void _setBusy(bool value) {
    if (mounted) setState(() => _busy = value);
  }

  @override
  Widget build(BuildContext context) {
    final database = ref.watch(localDatabaseProvider);
    final user = ref.watch(sessionProvider).asData?.value;
    final companyId = ref.watch(selectedCompanyProvider);
    final canManage =
        user?.isWorkspaceOwner == true &&
        user?.isActive == true &&
        user?.mustChangePassword == false;
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('البيانات المحلية'),
          actions: [
            const HeaderTools(),
            IconButton(
              tooltip: 'مصالحة العمليات غير المؤكدة',
              icon: const Icon(Icons.fact_check_outlined),
              onPressed:
                  _busy ||
                      database.asData?.value == null ||
                      !_canReviewOperations(database.asData!.value)
                  ? null
                  : () => _reviewOperations(database.asData!.value),
            ),
          ],
        ),
        body: database.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => _ErrorState(error: error),
          data: (database) => _ManagementBody(
            database: database,
            canManage: canManage,
            busy: _busy,
            onBackup: () => _exportBackup(database),
            onRestore: () => _restoreBackup(database),
            onCompanyProfileExport:
                companyId == null ||
                    LocalEntityStore(database)
                            .get('company', companyId)?['local_only'] !=
                        true
                ? null
                : () =>
                      _companyProfileFile(database, companyId, restore: false),
            onCompanyProfileRestore:
                companyId == null ||
                    LocalEntityStore(database)
                            .get('company', companyId)?['local_only'] !=
                        true
                ? null
                : () => _companyProfileFile(database, companyId, restore: true),
            onCompanyRecoveryExport:
                companyId == null ||
                    LocalEntityStore(database)
                            .get('company', companyId)?['local_only'] !=
                        true
                ? null
                : () =>
                      _companyRecoveryFile(database, companyId, recover: false),
            onPortableCompanyExport:
                companyId == null ||
                    LocalEntityStore(database)
                            .get('company', companyId)?['local_only'] !=
                        true
                ? null
                : () => _companyRecoveryFile(
                    database,
                    companyId,
                    recover: false,
                    portable: true,
                  ),
            onCompanyRecoveryRestore:
                companyId == null ||
                    LocalEntityStore(database)
                            .get('company', companyId)?['local_only'] !=
                        true
                ? null
                : () =>
                      _companyRecoveryFile(database, companyId, recover: true),
            missingRecoveryTargets: canManage
                ? database.missingWitnessedCompanyIds()
                : const [],
            onMissingRecovery: (id) => _companyRecoveryFile(
              database,
              id,
              recover: true,
              missingTarget: true,
            ),
            onReset: () => _confirmAndReset(database),
            onReview: () => _reviewLegacyFootprint(database),
            onRestoreReview: () => _reviewRestoreQuarantine(database),
          ),
        ),
      ),
    );
  }

  LocalBackupSecrets _backupSecrets() {
    final storage = ref.read(sessionStorageProvider);
    if (storage is! LocalCredentialStorage) {
      throw StateError('secure_storage_unavailable');
    }
    return LocalBackupSecrets(storage as LocalCredentialStorage);
  }

  Future<bool?> _confirmRestore(Map<String, int> counts) {
    final total = counts.values.fold<int>(0, (sum, value) => sum + value);
    return _typedConfirmation(
      title: 'استبدال البيانات المحلية؟',
      description:
          'تم فحص النسخة وتحتوي $total سجلاً. هذه استعادة لجميع الشركات في مساحة العمل، وليست للشركة المختارة فقط. ستُستبدل بيانات الأعمال وقائمة المزامنة والتعارضات مع حفظ هوية هذا الجهاز. ستبقى المزامنة الخارجية معلّقة للمراجعة؛ لا تُرسل التجربة إلى خادم حقيقي. اكتب RESTORE للمتابعة.',
      word: 'RESTORE',
      action: 'استعادة واستبدال البيانات',
    );
  }

  Future<bool?> _typedConfirmation({
    required String title,
    required String description,
    required String word,
    required String action,
  }) {
    final controller = TextEditingController();
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final valid = controller.text.trim() == word;
          return AlertDialog(
            title: Text(title),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(description),
                const SizedBox(height: 16),
                TextField(
                  controller: controller,
                  autofocus: true,
                  onChanged: (_) => setDialogState(() {}),
                  decoration: InputDecoration(labelText: word),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: valid
                    ? () => Navigator.pop(dialogContext, true)
                    : null,
                child: Text(action),
              ),
            ],
          );
        },
      ),
    ).whenComplete(controller.dispose);
  }

  void _message(String text) {
    showAutoSnack(context, text);
  }
}
