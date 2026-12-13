import '../../core/widgets/header_tools.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/localization/app_strings.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../../core/widgets/metadata_context.dart';
import 'cost_center_result.dart';
import '../catalog/catalog_repository.dart';
import '../catalog/inventory_admin_repository.dart';
import 'cost_center_admin_repository.dart';
import 'cost_center_admin_dialogs.dart';
import 'financial_reports_repository.dart';
import 'package:app/core/widgets/status_snack.dart';

class CostCenterAdminScreen extends ConsumerStatefulWidget {
  const CostCenterAdminScreen({super.key});
  @override
  ConsumerState<CostCenterAdminScreen> createState() =>
      _CostCenterAdminScreenState();
}

class _CostCenterAdminScreenState extends ConsumerState<CostCenterAdminScreen> {
  bool _busy = false;
  bool _review = false;
  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    ref.listen(sessionProvider, (_, _) {
      if (mounted && _busy) setState(() => _review = true);
    });
    ref.listen(selectedCompanyProvider, (_, _) {
      if (mounted && _busy) setState(() => _review = true);
    });
    final user = ref.watch(sessionProvider).asData?.value;
    if (user == null || !user.hasPermissionInAnyCompany('companies:manage')) {
      return Scaffold(
        appBar: AppBar(
          actions: const [HeaderTools()],
          title: Text(s.costCenterAdmin),
        ),
        body: Center(child: Text(s.permissionDenied)),
      );
    }
    final companies = ref.watch(companiesProvider);
    final companyId = ref.watch(selectedCompanyProvider);
    return Scaffold(
      appBar: AppBar(
        actions: const [HeaderTools()],
        title: Text(s.costCenterAdmin),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          companies.when(
            loading: () => const LinearProgressIndicator(),
            error: (_, _) => TextButton(
              onPressed: () => ref.invalidate(companiesProvider),
              child: Text(s.retry),
            ),
            data: (items) => DropdownButtonFormField<String>(
              key: ValueKey(companyId),
              initialValue:
                  items.any(
                    (c) =>
                        c.id == companyId &&
                        user.hasPermissionFor(c.id, 'companies:manage'),
                  )
                  ? companyId
                  : null,
              decoration: InputDecoration(labelText: s.selectCompany),
              items: items
                  .where((c) => user.hasPermissionFor(c.id, 'companies:manage'))
                  .map(
                    (c) => DropdownMenuItem(
                      value: c.id,
                      child: Text(c.nameFor(s.isArabic)),
                    ),
                  )
                  .toList(),
              onChanged: _busy || _review
                  ? null
                  : (value) => ref
                        .read(selectedCompanyProvider.notifier)
                        .select(value),
            ),
          ),
          const SizedBox(height: 12),
          if (_review)
            const Text(
              'يلزم الرجوع إلى السجل الأصلي ومراجعة النتيجة قبل إجراء جديد. أعد فتح الشاشة من السياق الحالي.',
            ),
          if (companyId != null &&
              user.isActive &&
              !user.mustChangePassword &&
              !user.isGuest &&
              user.hasPermissionFor(companyId, 'companies:manage')) ...[
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton.icon(
                onPressed: _busy || _review ? null : () => _create(companyId),
                icon: const Icon(Icons.add),
                label: Text(s.createCostCenter),
              ),
            ),
            const SizedBox(height: 12),
            ref
                .watch(adminCostCentersProvider(companyId))
                .when(
                  skipLoadingOnRefresh: false,
                  skipLoadingOnReload: false,
                  loading: () => const LinearProgressIndicator(),
                  error: (_, _) => _retry(
                    s,
                    () => ref.invalidate(adminCostCentersProvider(companyId)),
                  ),
                  data: (centers) => _centerList(companyId, centers, s),
                ),
          ],
        ],
      ),
    );
  }

  Widget _centerList(
    String companyId,
    List<Map<String, dynamic>> centers,
    AppStrings s,
  ) {
    if (centers.isEmpty) return Text(s.noCostCenters);
    final warehouses = ref.watch(adminCostCenterWarehousesProvider(companyId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final center in centers) ...[
          Card(
            child: ExpansionTile(
              leading: const Icon(Icons.account_tree_outlined),
              title: Text(
                '${'　' * _depth(center, centers)}${s.isArabic ? center['name_ar'] : center['name_en']} · ${center['code']}',
              ),
              subtitle: Text(
                '${s.costCenterType}: ${_typeLabel(center['center_type']?.toString(), s)} · ${s.warehouseCount}: ${center['warehouses_count'] ?? 0}',
              ),
              children: [
                ListTile(
                  title: Text(s.assignWarehouse),
                  subtitle: Text(s.onlyBranchCenters),
                ),
                warehouses.when(
                  skipLoadingOnRefresh: false,
                  skipLoadingOnReload: false,
                  loading: () => const LinearProgressIndicator(),
                  error: (_, _) => _retry(
                    s,
                    () => ref.invalidate(
                      adminCostCenterWarehousesProvider(companyId),
                    ),
                  ),
                  data: (items) =>
                      _warehouseSelector(companyId, center, items, s),
                ),
                ListTile(
                  title: Text(s.centerAccess),
                  subtitle: Text(s.userIdServerValidates),
                ),
                _accessActions(companyId, center, s),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _warehouseSelector(
    String companyId,
    Map<String, dynamic> center,
    List<Map<String, dynamic>> warehouses,
    AppStrings s,
  ) {
    final current = warehouses
        .where(
          (item) =>
              item['cost_center_id']?.toString() == center['id'].toString(),
        )
        .toList();
    if (center['center_type'] != 'branch') {
      return const SizedBox.shrink();
    }
    return Column(
      children: [
        for (final warehouse in warehouses.where(
          (item) => item['is_active'] == 1 || item['is_active'] == true,
        ))
          ListTile(
            dense: true,
            title: Text(
              '${s.isArabic ? warehouse['name_ar'] : warehouse['name_en']} · ${warehouse['code']}',
            ),
            trailing: OutlinedButton(
              onPressed: _busy || _review
                  ? null
                  : () => _assign(companyId, warehouse, center, current),
              child: Text(
                current.any((item) => item['id'] == warehouse['id'])
                    ? s.unassign
                    : s.assign,
              ),
            ),
          ),
      ],
    );
  }

  Widget _accessActions(
    String companyId,
    Map<String, dynamic> center,
    AppStrings s,
  ) => Wrap(
    spacing: 8,
    children: [
      OutlinedButton.icon(
        onPressed: _busy || _review
            ? null
            : () => _access(companyId, center, false, s),
        icon: const Icon(Icons.person_add_alt_1),
        label: Text(s.grantAccess),
      ),
      OutlinedButton.icon(
        onPressed: _busy || _review
            ? null
            : () => _access(companyId, center, true, s),
        icon: const Icon(Icons.person_remove_alt_1),
        label: Text(s.revokeAccess),
      ),
    ],
  );

  Widget _retry(AppStrings s, VoidCallback retry) => TextButton.icon(
    onPressed: retry,
    icon: const Icon(Icons.refresh),
    label: Text(s.retry),
  );

  int _depth(Map<String, dynamic> center, List<Map<String, dynamic>> items) {
    final index = {for (final item in items) item['id'].toString(): item};
    var parent = center['parent_id']?.toString();
    var depth = 0;
    final seen = <String>{};
    while (parent != null && index.containsKey(parent) && seen.add(parent)) {
      depth++;
      parent = index[parent]?['parent_id']?.toString();
    }
    return depth.clamp(0, 8);
  }

  String _typeLabel(String? type, AppStrings s) => switch (type) {
    'branch' => s.branch,
    'department' => s.department,
    'project' => s.project,
    _ => s.other,
  };

  Future<void> _create(String companyId) async {
    if (_busy || _review) return;
    final current = pinMetadataContext(ref, companyId);
    setState(() => _busy = true);
    final repository = ref.read(costCenterAdminRepositoryProvider);
    try {
      final parents = await ref.read(
        adminCostCentersProvider(companyId).future,
      );
      if (!mounted || !current()) return;
      final saved = await showCostCenterDialog(
        context,
        parents,
        isCurrent: current,
        onFailure: () {
          _review = true;
        },
        onSave: (draft) async {
          if (!current()) throw StateError('cost_center_context_changed');
          final result = await repository.create(companyId, draft);
          if (result != CostCenterOutcome.acknowledged || !current()) {
            throw const CostCenterUncertain();
          }
        },
      );
      if (!mounted || !current()) return;
      ref.invalidate(adminCostCentersProvider(companyId));
      ref.invalidate(financialCostCentersProvider(companyId));
      if (saved == true) {
        showAutoSnack(context, 'تم التحقق من حفظ مركز التكلفة لدى السيرفر.');
      }
    } catch (_) {
      if (mounted) {
        showAutoSnack(context, 'تعذر التحقق من قائمة المراكز أو سياق الشركة؛ لم يُنشأ بديل محلي.',);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _assign(
    String companyId,
    Map<String, dynamic> warehouse,
    Map<String, dynamic> center,
    List<Map<String, dynamic>> current,
  ) async {
    final id = warehouse['id'].toString();
    final assigned = current.any((item) => item['id']?.toString() == id);
    final centerId = assigned ? null : center['id'].toString();
    await _run(
      companyId,
      () => ref
          .read(costCenterAdminRepositoryProvider)
          .assignWarehouse(companyId, id, centerId),
      () {
        ref.invalidate(adminCostCenterWarehousesProvider(companyId));
        ref.invalidate(adminCostCentersProvider(companyId));
        ref.invalidate(adminWarehousesProvider(companyId));
      },
    );
  }

  Future<void> _access(
    String companyId,
    Map<String, dynamic> center,
    bool revoke,
    AppStrings s,
  ) async {
    if (_busy || _review) return;
    final current = pinMetadataContext(ref, companyId);
    setState(() => _busy = true);
    String? id;
    try {
      id = await showUserIdDialog(
        context,
        revoke ? s.revokeAccess : s.grantAccess,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted || id == null || !current() || _review) return;
    final user = id;
    await _run(companyId, () {
      final repository = ref.read(costCenterAdminRepositoryProvider);
      return revoke
          ? repository.revoke(companyId, center['id'].toString(), user)
          : repository.grant(companyId, center['id'].toString(), user);
    }, () {});
  }

  Future<void> _run(
    String companyId,
    Future<CostCenterOutcome> Function() action,
    VoidCallback refresh,
  ) async {
    if (_busy || _review) return;
    final current = pinMetadataContext(ref, companyId);
    if (!current()) return;
    setState(() => _busy = true);
    try {
      final result = await action();
      if (!mounted) return;
      if (!current() || result != CostCenterOutcome.acknowledged) {
        throw const CostCenterUncertain();
      }
      refresh();
      showAutoSnack(context, context.strings.centerActionSaved);
    } catch (_) {
      if (mounted) {
        setState(() => _review = true);
        showAutoSnack(context, 'لم يُتحقق من اعتماد الإجراء. راجع السجل الأصلي قبل المحاولة؛ لا منح أو تعيين محلي بديل عند انقطاع الاتصال.',);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}
