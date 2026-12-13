import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import 'native_definition_manifest.dart';
import 'native_definition_mapping_fields.dart';
import '../../core/local_offline/local_offline_config.dart';
import '../../core/networking/native_host_provider.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import 'native_identity_import_service.dart';
import 'native_permission_review_details.dart';
import 'native_permission_reconcile_dialog.dart';
import 'native_account_key_dialog.dart';
import 'native_company_policy_dialog.dart';
import 'native_company_settings_dialog.dart';

class NativeIdentityImportAction extends ConsumerWidget {
  const NativeIdentityImportAction({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => _NativeIdentityForm(
    key: ValueKey((
      ref.watch(sessionProvider).asData?.value,
      ref.watch(localDatabaseProvider).asData?.value,
      ref.watch(networkSettingsProvider),
      ref.watch(selectedCompanyProvider),
      ref.watch(selectedWarehouseProvider),
    )),
  );
}

class _NativeIdentityForm extends ConsumerStatefulWidget {
  const _NativeIdentityForm({super.key});
  @override
  ConsumerState<_NativeIdentityForm> createState() =>
      _NativeIdentityFormState();
}

class _NativeIdentityFormState extends ConsumerState<_NativeIdentityForm> {
  final _password = TextEditingController();
  bool _busy = false;
  bool _definitions = false;
  bool _permissions = false;
  final _companyCodes = <String, String>{},
      _inventoryAccounts = <String, String>{};
  String? _message;
  String t(String ar, String en) =>
      Localizations.localeOf(context).languageCode == 'ar' ? ar : en;
  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    final actor = ref.read(sessionProvider).asData?.value;
    final settings = ref.read(networkSettingsProvider);
    final company = ref.read(selectedCompanyProvider),
        warehouse = ref.read(selectedWarehouseProvider);
    bool current() =>
        mounted &&
        identical(actor, ref.read(sessionProvider).asData?.value) &&
        identical(settings, ref.read(networkSettingsProvider)) &&
        company == ref.read(selectedCompanyProvider) &&
        warehouse == ref.read(selectedWarehouseProvider);
    final service = ref.read(nativeIdentityImportProvider);
    try {
      final password = _password.text;
      _password.clear();
      final review = await service.preview(
        password,
        permissionsOnly: _permissions,
        definitionMapping: (_definitions || _permissions)
            ? NativeDefinitionMapping(
                companyCodes: _companyCodes,
                inventoryAccounts: _inventoryAccounts,
              )
            : null,
      );
      if (!mounted || !current()) return;
      final confirmed = await showDialog<Object>(
        context: context,
        builder: (dialog) => Consumer(
          builder: (context, ref, _) {
            ref.watch(sessionProvider);
            ref.watch(networkSettingsProvider);
            ref.watch(localDatabaseProvider);
            ref.watch(selectedCompanyProvider);
            ref.watch(selectedWarehouseProvider);
            final valid = review.isCurrent;
            return AlertDialog(
              title: Text(
                _permissions
                    ? t(
                        'مراجعة صلاحيات الشركات الأصلية',
                        'Review original company permissions',
                      )
                    : _definitions
                    ? t(
                        'نقل تعريفات المساحة محلياً',
                        'Transfer workspace definitions locally',
                      )
                    : t(
                        'نقل تعريفات الحسابات إلى المشغّل المحلي',
                        'Transfer identities to the local runtime',
                      ),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      valid
                          ? review.permissions != null
                                ? t(
                                    'ستُنشأ ${review.permissions!.scopeCount} مجموعة صلاحيات شركة مطابقة للمصدر، بإجمالي ${review.permissions!.permissionRows} ربط صلاحية. لا ترقية من اسم الدور، ولا تحويل مستخدم شركة إلى مالك، ولا جمع صلاحيات بين الشركات. الحسابات الموقوفة تبقى موقوفة. لا يُرفع الحجر ولا تُفعّل الأعمال. أوافق على هذه المطابقة المحددة.',
                                    '${review.permissions!.scopeCount} original company permission sets (${review.permissions!.permissionRows} permission links) will be recorded exactly. Role names never promote a company user to workspace owner; permissions are not combined across companies. Suspended accounts stay suspended. Authority and business quarantine remains. I approve this exact reconciliation.',
                                  )
                                : review.definitions != null
                                ? t(
                                    'سيُنقل ${review.definitions!.companies} شركة و${review.definitions!.accounts} حساب دليل و${review.definitions!.warehouses} مستودع و${review.definitions!.costCenters} مركز تكلفة، بالمعرّفات الأصلية والروابط التي راجعتها، عبر دفعات مشفرة ثم حفظ ذري واحد. لا تعديل على تعريف موجود مختلف، ولا أرصدة أو قيود أو منح وصول لمراكز التكلفة أو ترقية صلاحيات أو رفع للحجر. أوافق على هذا النقل المحدد.',
                                    '${review.definitions!.companies} companies, ${review.definitions!.accounts} chart accounts and ${review.definitions!.warehouses} warehouses and ${review.definitions!.costCenters} cost centers will transfer with original IDs and reviewed links, in encrypted chunks followed by one atomic commit. No different existing definitions are overwritten; no balances, journals, cost-center access grants, permission grants or quarantine release. I approve this specific transfer.',
                                  )
                                : t(
                                    'سيُنقل ${review.userCount} حساباً بمعرّفاتها وأسماء دخولها وبصمات كلمات مرورها القائمة إلى المشغّل المثبت على هذا الجهاز فقط، عبر قناة مشفرة. لن تُرسل كلمات المرور أو تُدمج الحسابات بسبب رقم اتصال مشترك.\n\nهذه خطوة نقل هوية فعلية فقط؛ لا تنقل الأعمال أو تفعّل الأدوار أو ترفع الحجر. تبقى بيانات التطبيق والحسابات الأصلية كما هي. أوافق على هذا النقل المحلي المحدد.',
                                    '${review.userCount} existing accounts, exact IDs, login aliases and existing password verifiers will transfer only to the pinned runtime on this device over an encrypted channel. No plaintext passwords or account merging by shared contact.\n\nThis is identity transfer only: no business data or role activation, and quarantine remains. Original app data and accounts stay unchanged. I approve this specific local transfer.',
                                  )
                          : t(
                              'تغير النطاق أو انتهت المراجعة. أعد التحقق.',
                              'The context changed or review expired. Verify again.',
                            ),
                    ),
                    if (valid && review.permissions != null)
                      NativePermissionReviewDetails(
                        transfer: review.permissions!,
                      ),
                  ],
                ),
              ),
              actions: [
                if (_definitions && !_permissions)
                  for (final kind in ['profile', 'tax'])
                    TextButton(
                      key: Key('native-company-settings-$kind-open'),
                      onPressed: valid
                          ? () => Navigator.pop(dialog, 'settings-$kind')
                          : null,
                      child: Text(
                        kind == 'profile'
                            ? t('ملف الشركة الأصلي', 'Original company profile')
                            : t(
                                'التاريخ الضريبي الأصلي',
                                'Original tax history',
                              ),
                      ),
                    ),
                if (_definitions && !_permissions)
                  TextButton(
                    key: const Key('native-company-policy-open'),
                    onPressed: valid
                        ? () => Navigator.pop(dialog, 'company-policy')
                        : null,
                    child: Text(
                      t('مراجعة سياسة الشركة', 'Review company policy'),
                    ),
                  ),
                if (_definitions && !_permissions)
                  TextButton(
                    key: const Key('native-account-keys-open'),
                    onPressed: valid
                        ? () => Navigator.pop(dialog, 'account-keys')
                        : null,
                    child: Text(
                      t('مراجعة مفاتيح المحاسبة', 'Review accounting keys'),
                    ),
                  ),
                if (_definitions && !_permissions)
                  TextButton(
                    key: const Key('native-definition-reconcile-open'),
                    onPressed: valid
                        ? () => Navigator.pop(dialog, 'definition-reconcile')
                        : null,
                    child: Text(
                      t(
                        'مراجعة تحديث تعريفات موجودة',
                        'Review existing definition updates',
                      ),
                    ),
                  ),
                if (!_permissions && !_definitions)
                  TextButton(
                    key: const Key('native-identity-reconcile-open'),
                    onPressed: valid
                        ? () => Navigator.pop(dialog, 'identity-reconcile')
                        : null,
                    child: Text(
                      t(
                        'مصالحة بيانات دخول موجودة',
                        'Reconcile existing login identity',
                      ),
                    ),
                  ),
                if (_permissions)
                  TextButton(
                    key: const Key('native-permission-reconcile-open'),
                    onPressed: valid
                        ? () => Navigator.pop(dialog, 'reconcile')
                        : null,
                    child: Text(
                      t('مصالحة هدف غير فارغ', 'Reconcile nonempty target'),
                    ),
                  ),
                TextButton(
                  onPressed: () => Navigator.pop(dialog, false),
                  child: Text(t('إلغاء', 'Cancel')),
                ),
                FilledButton(
                  key: const Key('native-identity-confirm'),
                  onPressed: valid ? () => Navigator.pop(dialog, true) : null,
                  child: Text(
                    _permissions
                        ? t(
                            'أوافق على الصلاحيات المحددة',
                            'Approve exact permissions',
                          )
                        : t(
                            'أوافق على نقل التعريفات فقط',
                            'Approve identity transfer only',
                          ),
                  ),
                ),
              ],
            );
          },
        ),
      );
      if (!mounted || !current()) return;
      if (confirmed == 'settings-profile' || confirmed == 'settings-tax') {
        final saved = await showDialog<bool>(
          context: context,
          builder: (_) => NativeCompanySettingsDialog(
            importer: service,
            review: review,
            kind: confirmed == 'settings-profile' ? 'profile' : 'tax',
          ),
        );
        if (saved == true && current()) {
          setState(
            () => _message = t(
              'حُفظ إيصال الإعدادات الأصلية؛ الحجر قائم والبيانات المحلية لم تتغير.',
              'Original settings receipt recorded; quarantine remains and local data is unchanged.',
            ),
          );
        }
        return;
      }
      if (confirmed == 'company-policy') {
        final saved = await showDialog<bool>(
          context: context,
          builder: (_) =>
              NativeCompanyPolicyDialog(importer: service, review: review),
        );
        if (saved == true && current()) {
          setState(
            () => _message = t(
              'حُفظ إيصال سياسة الشركة واعتماداتها الأصلية؛ الحجر قائم ولا تغيير لبيانات التطبيق المحلية.',
              'Company policy receipt and original approval evidence recorded; quarantine remains and local app data is unchanged.',
            ),
          );
        }
        return;
      }
      if (confirmed == 'account-keys') {
        final saved = await showDialog<bool>(
          context: context,
          builder: (_) =>
              NativeAccountKeyDialog(importer: service, review: review),
        );
        if (saved == true && current()) {
          setState(
            () => _message = t(
              'حُفظ إيصال مفاتيح المحاسبة المحددة؛ الحجر قائم وبيانات التطبيق لم تتغير.',
              'Selected accounting-key receipt recorded; quarantine remains and app data is unchanged.',
            ),
          );
        }
        return;
      }
      if (confirmed == 'reconcile' ||
          confirmed == 'identity-reconcile' ||
          confirmed == 'definition-reconcile') {
        final saved = await showDialog<bool>(
          context: context,
          builder: (_) => NativePermissionReconcileDialog(
            importer: service,
            review: review,
            identityOnly: confirmed == 'identity-reconcile',
            definitionsOnly: confirmed == 'definition-reconcile',
          ),
        );
        if (saved == true && current()) {
          setState(
            () => _message = t(
              'حُفظت عملية المصالحة المحددة؛ يمكن سحب الصلاحيات لاحقاً، والحجر ما زال قائماً.',
              'The selected reconciliation was recorded; permissions may be revoked later, and quarantine remains.',
            ),
          );
        }
        return;
      }
      if (confirmed != true) return;
      await service.confirm(review);
      if (current()) {
        setState(
          () => _message = _permissions
              ? t(
                  'تأكد حفظ صلاحيات الشركات المطابقة للمصدر. لا تفعيل للأعمال أو رفع للحجر، ولا تغيير في حسابات التطبيق المحلية.',
                  'Exact original company permissions are confirmed. Business authority remains quarantined and local app accounts are unchanged.',
                )
              : _definitions
              ? t(
                  'تأكد نقل تعريفات المساحة؛ الأرصدة والأعمال والصلاحيات لم تُفعّل والحجر قائم.',
                  'Workspace definitions are confirmed; balances, business data and permissions are not activated, and quarantine remains.',
                )
              : t(
                  'تأكد نقل تعريفات الحسابات إلى المشغّل المحلي. الصلاحيات والأعمال ما زالت محجورة ولم تتغير بيانات التطبيق.',
                  'Identity transfer to the local runtime is confirmed. Roles and business data remain quarantined; app data is unchanged.',
                ),
        );
      }
    } catch (_) {
      if (current()) {
        setState(
          () => _message = t(
            'لم تتأكد نتيجة نقل التعريفات. أعد التحقق والمراجعة بنفس البيانات؛ لا تغيّر الهويات لإعادة المحاولة. بقي الحجر قائماً.',
            'Identity transfer is not confirmed. Verify and review again with the same data; do not change identities to retry. Quarantine remains.',
          ),
        );
      }
    } finally {
      service.cancelReview();
      if (mounted) {
        _password.clear();
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final host = ref.watch(nativeHostProvider).asData?.value;
    final actor = ref.watch(sessionProvider).asData?.value;
    final db = ref.watch(localDatabaseProvider).asData?.value;
    if (actor == null ||
        !actor.isWorkspaceOwner ||
        !actor.isActive ||
        actor.mustChangePassword) {
      return const SizedBox.shrink();
    }
    final settings = ref.watch(networkSettingsProvider);
    final allowed =
        !_busy &&
        !localOfflineReview &&
        actor.isWorkspaceOwner &&
        actor.isActive &&
        !actor.mustChangePassword &&
        db != null &&
        !db.isClosed &&
        !db.isMaintenanceActive &&
        !db.requiresRestoreReview &&
        settings.allowsNetwork &&
        settings.isMainServer &&
        settings.preferredLink == SyncLink.localServer &&
        host?.running == true &&
        host?.runtimeVerified == true;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        CheckboxListTile(
          key: const Key('native-definition-mode'),
          value: _definitions,
          title: Text(
            t(
              'نقل الشركات ودليل الحسابات والمستودعات بعد الهوية',
              'Transfer companies, chart and warehouses after identities',
            ),
          ),
          onChanged: !_busy
              ? (value) => setState(() {
                  // R169: الخياران قابلان للجمع؛ الصلاحيات لا تُنقل إلا مع
                  // التعريفات (شرط الخدمة native_permission_definitions_required)
                  _definitions = value == true || _permissions;
                  _message = null;
                  _password.clear();
                })
              : null,
        ),
        CheckboxListTile(
          key: const Key('native-permission-mode'),
          value: _permissions,
          title: Text(
            t(
              'مصالحة صلاحيات الشركات بعد نقل الهوية والتعريفات',
              'Reconcile company permissions after identity and definitions',
            ),
          ),
          onChanged: !_busy
              ? (value) => setState(() {
                  // R169: تفعيل الصلاحيات يفعّل التعريفات تلقائياً لأن الخدمة
                  // تبني ربط الصلاحيات فوق التعريفات المنقولة نفسها.
                  _permissions = value == true;
                  _definitions = _definitions || value == true;
                  _message = null;
                  _password.clear();
                })
              : null,
        ),
        if ((_definitions || _permissions) && db != null)
          NativeDefinitionMappingFields(
            store: LocalEntityStore(db),
            companyCodes: _companyCodes,
            inventoryAccounts: _inventoryAccounts,
            enabled: allowed,
            onCompany: (id, value) => _companyCodes[id] = value,
            onInventory: (id, value) =>
                setState(() => _inventoryAccounts[id] = value),
          ),
        TextField(
          controller: _password,
          key: const Key('native-identity-password'),
          obscureText: true,
          enabled: allowed,
          autocorrect: false,
          enableSuggestions: false,
          maxLength: 256,
          decoration: InputDecoration(
            labelText: t('كلمة مرور المالك الحالي', 'Existing owner password'),
            counterText: '',
          ),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          key: const Key('native-identity-open'),
          onPressed: allowed ? _run : null,
          icon: const Icon(Icons.manage_accounts_outlined),
          label: Text(
            t(
              _busy
                  ? 'جارٍ التحقق…'
                  : _permissions
                  ? 'مراجعة صلاحيات الشركات'
                  : _definitions
                  ? 'مراجعة نقل تعريفات المساحة'
                  : 'نقل تعريفات الحسابات محلياً',
              _busy
                  ? 'Verifying…'
                  : _permissions
                  ? 'Review company permissions'
                  : _definitions
                  ? 'Review workspace definition transfer'
                  : 'Transfer account identities locally',
            ),
          ),
        ),
        if (_message != null)
          Semantics(liveRegion: true, child: Text(_message!)),
      ],
    );
  }
}
