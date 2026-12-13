import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/local_offline/local_offline_config.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import 'workspace_scope_review.dart';

/// One panel inside the existing operation/sync settings. No duplicate route,
/// account session, connection toggle or authority acceptance control.
class WorkspaceScopeReviewPanel extends ConsumerWidget {
  const WorkspaceScopeReviewPanel({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      _WorkspaceScopeReviewForm(
        key: ValueKey((
          ref.watch(sessionProvider).asData?.value,
          ref.watch(localDatabaseProvider).asData?.value,
          ref.watch(networkSettingsProvider),
          ref.watch(selectedCompanyProvider),
          ref.watch(selectedWarehouseProvider),
        )),
      );
}

class _WorkspaceScopeReviewForm extends ConsumerStatefulWidget {
  const _WorkspaceScopeReviewForm({super.key});
  @override
  ConsumerState<_WorkspaceScopeReviewForm> createState() =>
      _WorkspaceScopeReviewPanelState();
}

class _WorkspaceScopeReviewPanelState
    extends ConsumerState<_WorkspaceScopeReviewForm> {
  final _owner = TextEditingController(), _password = TextEditingController();
  final _company = TextEditingController(),
      _warehouse = TextEditingController();
  bool _busy = false;
  String? _message;
  Object? _messageActor, _messageSettings, _messageDatabase;
  String? _messageCompany, _messageWarehouse;
  @override
  void dispose() {
    for (final controller in [_owner, _password, _company, _warehouse]) {
      controller.dispose();
    }
    super.dispose();
  }

  String t(String ar, String en) =>
      Localizations.localeOf(context).languageCode == 'ar' ? ar : en;

  Future<void> _preview() async {
    final actor = ref.read(sessionProvider).asData?.value;
    final settings = ref.read(networkSettingsProvider);
    final db = ref.read(localDatabaseProvider).asData?.value;
    final company = ref.read(selectedCompanyProvider),
        warehouse = ref.read(selectedWarehouseProvider);
    bool current() =>
        mounted &&
        identical(actor, ref.read(sessionProvider).asData?.value) &&
        identical(settings, ref.read(networkSettingsProvider)) &&
        identical(db, ref.read(localDatabaseProvider).asData?.value) &&
        company == ref.read(selectedCompanyProvider) &&
        warehouse == ref.read(selectedWarehouseProvider);
    setState(() {
      _busy = true;
      _message = null;
    });
    final password = _password.text;
    _password.clear(); // Never retain it in the panel or in a confirmation.
    try {
      final service = ref.read(workspaceScopeReviewProvider);
      final review = await service.preview(
        localOwnerIdentifier: _owner.text,
        password: password,
        remoteCompanyId: _company.text.trim(),
        remoteWarehouseId: _warehouse.text.trim(),
      );
      if (!mounted || !current()) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => Consumer(
          builder: (context, ref, _) {
            ref.watch(sessionProvider);
            ref.watch(networkSettingsProvider);
            ref.watch(selectedCompanyProvider);
            ref.watch(selectedWarehouseProvider);
            ref.watch(localDatabaseProvider);
            final valid = review.isCurrent;
            return AlertDialog(
              title: Text(
                t('تأكيد مطابقة المساحة', 'Confirm workspace correspondence'),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (valid) ...[
                      Text(
                        t(
                          'الشركة المحلية: ${review.localCompanyName}',
                          'Local company: ${review.localCompanyName}',
                        ),
                      ),
                      Text(
                        t(
                          'المستودع المحلي: ${review.localWarehouseName}',
                          'Local warehouse: ${review.localWarehouseName}',
                        ),
                      ),
                      Text(
                        t(
                          'الشركة لدى السيرفر: ${review.remoteCompanyName}',
                          'Server company: ${review.remoteCompanyName}',
                        ),
                      ),
                      Text(
                        t(
                          'المستودع لدى السيرفر: ${review.remoteWarehouseName}',
                          'Server warehouse: ${review.remoteWarehouseName}',
                        ),
                      ),
                      SelectableText(
                        '${review.authority}\n${review.remoteAccountId}\n${review.localCompanyId} → ${review.remoteCompanyId}\n${review.localWarehouseId} → ${review.remoteWarehouseId}',
                      ),
                      const SizedBox(height: 12),
                      Text(
                        t(
                          'أوافق على حفظ هذه المطابقة فقط. لن تُنقل البيانات ولن تُفعّل المزامنة أو الحسابات. يلزم فحص بيانات الأعمال واعتمادها بصورة منفصلة.',
                          'I approve saving this correspondence only. No data will be transferred and no sync or account will be activated. Business data requires separate reconciliation and acceptance.',
                        ),
                      ),
                    ] else
                      Text(
                        t(
                          'تغير النطاق أو انتهت المراجعة. أعد التحقق قبل المتابعة.',
                          'The context changed or the review expired. Review again before continuing.',
                        ),
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: Text(t('إلغاء', 'Cancel')),
                ),
                FilledButton(
                  key: const Key('workspace-scope-confirm'),
                  onPressed: valid
                      ? () => Navigator.pop(dialogContext, true)
                      : null,
                  child: Text(
                    t('حفظ المطابقة فقط', 'Save correspondence only'),
                  ),
                ),
              ],
            );
          },
        ),
      );
      if (confirmed != true || !current()) return;
      await service.confirm(review);
      if (!current()) return;
      setState(() {
        _messageActor = actor;
        _messageSettings = settings;
        _messageDatabase = db;
        _messageCompany = company;
        _messageWarehouse = warehouse;
        _message = t(
          'حُفظت المطابقة فقط. بياناتك وهوياتك محفوظة دون نقل أو تفعيل.',
          'Correspondence saved only. Data and identities remain unchanged; no transfer or activation.',
        );
      });
    } catch (_) {
      if (current()) {
        setState(() {
          _messageActor = actor;
          _messageSettings = settings;
          _messageDatabase = db;
          _messageCompany = company;
          _messageWarehouse = warehouse;
          _message = t(
            'تعذر اعتماد المطابقة. تحقق من بيانات المالك وصلاحيات حساب السيرفر والاتصال ثم أعد المراجعة. لم تُنقل البيانات.',
            'The correspondence could not be recorded. Check local owner credentials, server permissions and connection, then review again. No data was transferred.',
          );
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final actor = ref.watch(sessionProvider).asData?.value;
    final db = ref.watch(localDatabaseProvider).asData?.value;
    final settings = ref.watch(networkSettingsProvider);
    final company = ref.watch(selectedCompanyProvider),
        warehouse = ref.watch(selectedWarehouseProvider);
    if (actor == null ||
        !actor.isActive ||
        actor.isGuest ||
        actor.mustChangePassword ||
        (!actor.isWorkspaceOwner &&
            !actor.hasPermissionInAnyCompany('companies:manage'))) {
      return const SizedBox.shrink();
    }
    final enabled =
        !localOfflineReview &&
        !_busy &&
        !actor.isLocalOnly &&
        settings.allowsNetwork &&
        db != null &&
        !db.isClosed &&
        !db.isMaintenanceActive &&
        !db.requiresRestoreReview &&
        company != null &&
        warehouse != null;
    final showMessage =
        identical(_messageActor, actor) &&
        identical(_messageSettings, settings) &&
        identical(_messageDatabase, db) &&
        _messageCompany == company &&
        _messageWarehouse == warehouse;
    Widget field(
      TextEditingController controller,
      String key,
      String label, {
      bool password = false,
    }) => Padding(
      padding: const EdgeInsets.only(top: 10),
      child: TextField(
        controller: controller,
        key: Key(key),
        enabled: !_busy,
        obscureText: password,
        autocorrect: false,
        enableSuggestions: false,
        maxLength: password ? 256 : 254,
        decoration: InputDecoration(labelText: label, counterText: ''),
      ),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              t(
                'مطابقة المساحة المحلية بالسيرفر',
                'Local workspace and server correspondence',
              ),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            field(
              _owner,
              'workspace-local-owner',
              t('معرّف دخول المالك المحلي', 'Local owner login identifier'),
            ),
            field(
              _password,
              'workspace-local-password',
              t('كلمة مرور المالك المحلي', 'Local owner password'),
              password: true,
            ),
            field(
              _company,
              'workspace-remote-company',
              t('معرّف الشركة لدى السيرفر', 'Server company identifier'),
            ),
            field(
              _warehouse,
              'workspace-remote-warehouse',
              t('معرّف المستودع لدى السيرفر', 'Server warehouse identifier'),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              key: const Key('workspace-scope-preview'),
              onPressed: enabled ? _preview : null,
              icon: const Icon(Icons.fact_check_outlined),
              label: Text(
                t(
                  _busy ? 'جارٍ التحقق…' : 'مراجعة المطابقة',
                  _busy ? 'Verifying…' : 'Review correspondence',
                ),
              ),
            ),
            if (showMessage && _message != null)
              Semantics(liveRegion: true, child: Text(_message!)),
          ],
        ),
      ),
    );
  }
}
