import '../../core/widgets/header_tools.dart';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/localization/app_strings.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../../core/widgets/document_nav_bar.dart';
import 'catalog_repository.dart';
import 'inventory_admin_repository.dart';
import 'inventory_history_panels.dart';
import 'inventory_operations_panel.dart';
import 'package:app/core/widgets/status_snack.dart';

class InventoryAdminScreen extends ConsumerStatefulWidget {
  const InventoryAdminScreen({super.key});
  @override
  ConsumerState<InventoryAdminScreen> createState() =>
      _InventoryAdminScreenState();
}

class _InventoryAdminScreenState extends ConsumerState<InventoryAdminScreen> {
  bool _busy = false;
  String? _selectedWarehouseId;

  // R163: فلسفة شاشة الكتالوج — تنقّل السابق/التالي بين بطاقات التقييم
  // ورقم الحركة بين الرمزين، وحفظ بثلاث حالات (أحمر معلّق، أخضر نجاح،
  // أبيض سكون). منطق StockMove نفسه لم يُمس.
  int _valuationIndex = 0;
  _InvSaveState _save = _InvSaveState.idle;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final user = ref.watch(sessionProvider).asData?.value;
    final companies = ref.watch(companiesProvider);
    final companyOptions = (companies.asData?.value ?? const <StoreCompany>[])
        .where(
          (item) =>
              user?.hasPermissionFor(item.id, 'inventory:write') == true ||
              user?.hasPermissionFor(item.id, 'companies:manage') == true ||
              user?.hasPermissionFor(item.id, 'reports:read') == true,
        )
        .toList();
    final selectedCompanyId = ref.watch(selectedCompanyProvider);
    final companyId = companyOptions.any((item) => item.id == selectedCompanyId)
        ? selectedCompanyId
        : null;
    final selectedCompany = companyOptions
        .where((item) => item.id == companyId)
        .firstOrNull;
    final currency = selectedCompany?.currency;
    final currencyUnits = ref.watch(currenciesProvider);
    final currencyUnit = currencyUnits.asData?.value
        .where((item) => item.code == currency)
        .firstOrNull;
    final canViewWarehouses =
        companyId != null &&
        user?.hasPermissionFor(companyId, 'inventory:write') == true;
    final canCreate =
        companyId != null &&
        user?.hasPermissionFor(companyId, 'companies:manage') == true;
    final canViewValuation =
        companyId != null &&
        user?.hasPermissionFor(companyId, 'reports:read') == true;
    final canOpen =
        companyId != null &&
        (user?.hasPermissionFor(companyId, 'inventory:write') == true ||
            user?.hasPermissionFor(companyId, 'companies:manage') == true ||
            user?.hasPermissionFor(companyId, 'reports:read') == true);
    if (!canOpen) return const SizedBox.shrink();
    return Scaffold(
      appBar: AppBar(
        title: Text(s.adminInventory),
        actions: [
          const HeaderTools(),
          if (canViewValuation)
            IconButton(
              tooltip: s.financialReports,
              onPressed: () => context.push('/admin/reports'),
              icon: const Icon(Icons.assessment_outlined),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          companies.when(
            loading: () => const LinearProgressIndicator(),
            error: (error, _) => TextButton(
              onPressed: () => ref.invalidate(companiesProvider),
              child: Text(s.retry),
            ),
            data: (_) => companyOptions.isEmpty
                ? Text(s.selectCompany)
                : DropdownButtonFormField<String>(
                    key: ValueKey(companyId),
                    initialValue: companyId,
                    decoration: InputDecoration(labelText: s.selectCompany),
                    items: companyOptions
                        .map(
                          (item) => DropdownMenuItem(
                            value: item.id,
                            child: Text(
                              '${item.nameFor(s.isArabic)} · ${item.currency}',
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (value) => ref
                        .read(selectedCompanyProvider.notifier)
                        .select(value),
                  ),
          ),
          const SizedBox(height: 12),
          if (canCreate) ...[
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton.tonalIcon(
                key: const Key('inventory-create-warehouse'),
                style: FilledButton.styleFrom(
                  backgroundColor: _save == _InvSaveState.pending
                      ? Colors.red.shade700
                      : _save == _InvSaveState.saved
                      ? const Color(0xFF166534)
                      : null,
                  foregroundColor: _save == _InvSaveState.idle
                      ? null
                      : Colors.white,
                ),
                onPressed: _busy ? null : () => _createWarehouse(companyId),
                icon: _save == _InvSaveState.pending
                    ? const Icon(Icons.hourglass_top_outlined)
                    : const Icon(Icons.add_business_outlined),
                label: Text(
                  _save == _InvSaveState.pending
                      ? 'جارٍ الحفظ…'
                      : _save == _InvSaveState.saved
                      ? 'حُفظ ✓'
                      : s.createWarehouse,
                ),
              ),
            ),
          ],
          if (canViewWarehouses) ...[
            const SizedBox(height: 12),
            Text(
              s.adminInventory,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            ref
                .watch(adminWarehousesProvider(companyId))
                .when(
                  loading: () => const LinearProgressIndicator(),
                  error: (error, _) => _retry(
                    context,
                    s,
                    () => ref.invalidate(adminWarehousesProvider(companyId)),
                  ),
                  data: (items) =>
                      _warehouseContent(companyId, items, currencyUnit),
                ),
            if (canCreate)
              Text(
                s.inventoryPermissionNotice,
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
          if (canViewValuation) ...[
            const SizedBox(height: 20),
            Text(
              s.inventoryValuation,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            ref
                .watch(inventoryValuationProvider(companyId))
                .when(
                  loading: () => const LinearProgressIndicator(),
                  error: (error, _) => _retry(
                    context,
                    s,
                    () => ref.invalidate(inventoryValuationProvider(companyId)),
                  ),
                  data: (rows) {
                    if (rows.isEmpty) return Text(s.noInventory);
                    if (_valuationIndex >= rows.length) _valuationIndex = 0;
                    final unit = currencyUnits.asData?.value
                        .where((item) => item.code == currency)
                        .firstOrNull;
                    return Column(
                      children: [
                        DocumentNavBar(
                          index: _valuationIndex,
                          count: rows.length,
                          label: s.isArabic
                              ? '${rows[_valuationIndex]['warehouse_name']}'
                              : '${rows[_valuationIndex]['warehouse_code']}',
                          onMoved: (i) =>
                              setState(() => _valuationIndex = i),
                        ),
                        _valuationCard(
                          context,
                          s,
                          rows[_valuationIndex],
                          unit,
                          currency,
                        ),
                      ],
                    );
                  },
                ),
            Text(
              s.valuationPermissionNotice,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }

  Widget _valuationCard(
    BuildContext context,
    AppStrings s,
    Map<String, dynamic> row,
    CurrencyUnit? unit,
    String? currency,
  ) => Card(
    child: ListTile(
      leading: const Icon(Icons.assessment_outlined),
      title: Text(
        '${s.isArabic ? row['warehouse_name'] : row['warehouse_code']} · ${row['warehouse_code']}',
      ),
      subtitle: Text(
        '${s.stockedVariants}: ${row['stocked_variants']} · ${s.inventoryUnits}: ${row['units']}',
      ),
      trailing: Text(
        unit?.format(
              (row['value_minor'] as num?)?.toInt() ?? 0,
            ) ??
            '${row['value_minor']} ${currency ?? ''} minor',
      ),
    ),
  );

  Widget _warehouseContent(
    String companyId,
    List<Map<String, dynamic>> items,
    CurrencyUnit? currency,
  ) {
    final s = context.strings;
    if (items.isEmpty) return Text(s.noWarehouses);
    final active = items
        .where((item) => item['is_active'] == 1 || item['is_active'] == true)
        .toList();
    final selected =
        active.any((item) => item['id'].toString() == _selectedWarehouseId)
        ? _selectedWarehouseId
        : active.isEmpty
        ? null
        : active.first['id'].toString();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (active.isNotEmpty)
          DropdownButtonFormField<String>(
            key: ValueKey('$companyId:$selected'),
            initialValue: selected,
            decoration: InputDecoration(labelText: s.selectWarehouse),
            items: active
                .map(
                  (item) => DropdownMenuItem(
                    value: item['id'].toString(),
                    child: Text(
                      '${s.isArabic ? item['name_ar'] : item['name_en']} · ${item['code']}',
                    ),
                  ),
                )
                .toList(),
            onChanged: (value) => setState(() => _selectedWarehouseId = value),
          ),
        if (selected != null) ...[
          const SizedBox(height: 12),
          InventoryOperationsPanel(
            key: ValueKey('$companyId:$selected:operations'),
            companyId: companyId,
            warehouseId: selected,
          ),
          const SizedBox(height: 12),
          InventoryHistoryPanels(
            companyId: companyId,
            warehouseId: selected,
            currency: currency,
          ),
        ],
        for (final item in items)
          Card(
            child: ListTile(
              leading: const Icon(Icons.warehouse_outlined),
              title: Text(
                '${s.isArabic ? item['name_ar'] : item['name_en']} · ${item['code']}',
              ),
              subtitle: Text(
                '${item['is_active'] == 1 || item['is_active'] == true ? s.active : s.inactive} · ${item['storefront_enabled'] == 1 || item['storefront_enabled'] == true ? s.store : s.hidden}',
              ),
            ),
          ),
      ],
    );
  }

  Widget _retry(BuildContext context, AppStrings strings, VoidCallback retry) =>
      TextButton.icon(
        onPressed: retry,
        icon: const Icon(Icons.refresh),
        label: Text(strings.retry),
      );

  Future<void> _createWarehouse(String companyId) async {
    final result = await showWarehouseDialog(context);
    if (result == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final created = await ref
          .read(inventoryAdminRepositoryProvider)
          .createWarehouse(companyId, result);
      if (!mounted) return;
      setState(() => _save = _InvSaveState.saved);
      ref.invalidate(adminWarehousesProvider(companyId));
      ref.invalidate(warehousesProvider(companyId));
      ref.invalidate(productsProvider);
      showAutoSnack(context, created['local_only'] == true
                ? (context.strings.isArabic
                      ? 'أُنشئ المستودع محلياً على هذا الجهاز فقط.'
                      : 'Warehouse created locally on this device only.')
                : created['local_pending'] == true
                ? context.strings.syncPending
                : context.strings.warehouseCreated,);
    } catch (error) {
      if (!mounted) return;
      setState(() => _save = _InvSaveState.idle);
      final denied = error is DioException && error.response?.statusCode == 403;
      final code = error is StateError ? error.message : '';
      showAutoSnack(context, denied
                ? context.strings.permissionDenied
                : code == 'warehouse_code_exists'
                ? (context.strings.isArabic
                      ? 'رمز المستودع مستخدم بالفعل.'
                      : 'That warehouse code is already in use.')
                : code == 'warehouse_code_required'
                ? (context.strings.isArabic
                      ? 'رمز المستودع مطلوب.'
                      : 'Warehouse code is required.')
                : context.strings.networkError,);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

enum _InvSaveState { idle, pending, saved }

Future<Map<String, dynamic>?> showWarehouseDialog(BuildContext context) async {
  final code = TextEditingController(),
      ar = TextEditingController(),
      en = TextEditingController();
  final form = GlobalKey<FormState>();
  var storefront = true;
  final result = await showDialog<Map<String, dynamic>>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (dialog, setDialogState) => AlertDialog(
        title: Text(context.strings.createWarehouse),
        content: SizedBox(
          width: 420,
          child: Form(
            key: form,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _warehouseField(
                    code,
                    context.strings.warehouseCode,
                    pattern: RegExp(r'^[A-Z0-9_-]{2,20}$'),
                  ),
                  _warehouseField(ar, context.strings.nameArabic,
                      hintText: context.strings.warehouseNameHint),
                  _warehouseField(en, context.strings.nameEnglish,
                      hintText: context.strings.warehouseNameHint),
                  CheckboxListTile(
                    value: storefront,
                    contentPadding: EdgeInsets.zero,
                    title: Text(context.strings.storefrontEnabled),
                    onChanged: (value) =>
                        setDialogState(() => storefront = value ?? false),
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(context.strings.cancel),
          ),
          FilledButton(
            onPressed: () {
              if (!form.currentState!.validate()) return;
              Navigator.pop(dialog, {
                'code': code.text.trim(),
                'nameAr': ar.text.trim(),
                'nameEn': en.text.trim(),
                'storefrontEnabled': storefront,
              });
            },
            child: Text(context.strings.save),
          ),
        ],
      ),
    ),
  );
  code.dispose();
  ar.dispose();
  en.dispose();
  return result;
}

Widget _warehouseField(
  TextEditingController controller,
  String label, {
  RegExp? pattern,
  String? hintText,
}) => Padding(
  padding: const EdgeInsets.only(bottom: 10),
  child: TextFormField(
    controller: controller,
    textCapitalization: TextCapitalization.characters,
    decoration: InputDecoration(labelText: label, hintText: hintText),
    validator: (value) {
      final text = value?.trim() ?? '';
      if (text.length < 2 || (pattern != null && !pattern.hasMatch(text))) {
        return label;
      }
      return null;
    },
  ),
);
