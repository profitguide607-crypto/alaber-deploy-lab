import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/localization/app_strings.dart';
import 'catalog_repository.dart';
import 'inventory_admin_repository.dart';
import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/printing/snapshot_document_action.dart';
import '../../core/printing/record_print_projection.dart';
import '../../core/session/session_providers.dart';
import '../../core/routing/app_preferences.dart';

class InventoryHistoryPanels extends ConsumerWidget {
  const InventoryHistoryPanels({
    super.key,
    required this.companyId,
    required this.warehouseId,
    required this.currency,
  });
  final String companyId;
  final String warehouseId;
  final CurrencyUnit? currency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scope = WarehouseInventoryScope(companyId, warehouseId);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionTitle(
          context,
          context.strings.movementHistory,
          () => ref.invalidate(inventoryMovementsProvider(scope)),
        ),
        ref
            .watch(inventoryMovementsProvider(scope))
            .when(
              loading: () => const LinearProgressIndicator(),
              error: (error, _) => _retry(
                context,
                context.strings,
                () => ref.invalidate(inventoryMovementsProvider(scope)),
              ),
              data: (rows) => rows.isEmpty
                  ? Text(context.strings.empty)
                  : Column(
                      children: [
                        for (final row in rows)
                          _movementCard(context, row, ref),
                      ],
                    ),
            ),
        const SizedBox(height: 18),
        _sectionTitle(
          context,
          context.strings.inventoryAudit,
          () => ref.invalidate(inventoryAuditProvider(scope)),
        ),
        ref
            .watch(inventoryAuditProvider(scope))
            .when(
              loading: () => const LinearProgressIndicator(),
              error: (error, _) => _retry(
                context,
                context.strings,
                () => ref.invalidate(inventoryAuditProvider(scope)),
              ),
              data: (rows) => rows.isEmpty
                  ? Text(context.strings.empty)
                  : Column(
                      children: [
                        for (final row in rows) _auditCard(context, row),
                      ],
                    ),
            ),
      ],
    );
  }

  Widget _sectionTitle(
    BuildContext context,
    String title,
    VoidCallback refresh,
  ) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      children: [
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
        IconButton(
          tooltip: context.strings.retry,
          onPressed: refresh,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
  );

  Widget _movementCard(
    BuildContext context,
    Map<String, dynamic> row,
    WidgetRef ref,
  ) {
    final s = context.strings;
    if (row['unposted_local'] == true) {
      final details = row['pending_details'] as Map?;
      final operation =
          details?['operation']?.toString() ??
          row['operation']?.toString() ??
          '';
      return Card(
        color: Theme.of(context).colorScheme.tertiaryContainer,
        child: ListTile(
          leading: const Icon(Icons.pending_actions_outlined),
          title: Text(
            s.isArabic ? 'مسودة محلية غير مرحلة' : 'Unposted local draft',
          ),
          subtitle: Text(
            '${s.isArabic ? 'العملية' : 'Operation'}: $operation · ${row['reference'] ?? row['id'] ?? ''}\n'
            '${s.isArabic ? 'ليست ضمن الرصيد أو سجل التدقيق الرسمي، ولم تُرسل للخادم.' : 'Not included in official stock or audit totals and not sent to the server.'}',
          ),
          isThreeLine: true,
        ),
      );
    }
    final type = (row['movement_type'] ?? '').toString();
    final delta = (row['quantity_delta'] as num?)?.toInt() ?? 0;
    final name = s.isArabic
        ? (row['product_name_ar'] ?? row['variant_name'])
        : (row['product_name_en'] ?? row['variant_name']);
    final amount = (row['unit_cost_minor'] as num?)?.toInt() ?? 0;
    final timestamp = _date(row['created_at']);
    final direction = delta >= 0 ? s.movementIn : s.movementOut;
    return Card(
      child: ListTile(
        leading: Icon(delta >= 0 ? Icons.south_west : Icons.north_east),
        title: Text('$name · ${row['variant_sku'] ?? ''}'),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$direction: $delta · ${_movementLabel(s, type)} · ${row['receipt_number'] ?? row['source_id'] ?? ''}\n${row['reference'] ?? ''} · ${s.movementTime}: $timestamp · ${s.movementActor}: ${row['actor_name'] ?? '—'}\n${s.journalNumber}: ${row['entry_number'] ?? '—'}',
            ),
            SnapshotDocumentAction(
              companyId: companyId,
              documentId: '${row['id']}',
              scopeKey: warehouseId,
              label: 'معاينة حركة المخزون',
              canRead: (r) =>
                  r.read(selectedCompanyProvider) == companyId &&
                  r
                          .read(sessionProvider)
                          .asData
                          ?.value
                          ?.hasPermissionFor(companyId, 'inventory:write') ==
                      true,
              snapshot: (r) {
                if (row['id'] == null ||
                    (row['company_id'] != null &&
                        row['company_id'] != companyId) ||
                    (row['warehouse_id'] != null &&
                        row['warehouse_id'] != warehouseId)) {
                  throw StateError('stock_document_scope_invalid');
                }
                final values = RecordPrintProjection(
                  LocalEntityStore(r.read(localDatabaseProvider).requireValue),
                  companyId,
                );
                final canValue =
                    r
                        .read(sessionProvider)
                        .asData
                        ?.value
                        ?.hasPermissionFor(companyId, 'reports:read') ==
                    true;
                return DocumentSnapshot(
                  title: 'حركة مخزون',
                  companyName: values.companyName,
                  identity: '${row['id']}',
                  fields: [
                    ('المستودع', warehouseId),
                    ('الصنف', '${name ?? row['variant_id'] ?? ''}'),
                    ('نوع الحركة', _movementLabel(s, type)),
                    (
                      'الكمية',
                      '${RecordPrintProjection.integer(row['quantity_delta'])}',
                    ),
                    ('التاريخ', timestamp),
                    (
                      'المرجع',
                      '${row['reference'] ?? row['receipt_number'] ?? ''}',
                    ),
                    if (canValue)
                      (
                        'سعر التكلفة',
                        values.money(
                          row['unit_cost_minor'],
                          '${row['currency']}',
                        ),
                      ),
                  ],
                  notice: 'نسخة من الحركة المعروضة في سجل المخزون؛ لا تسجل استلامًا أو صرفًا أو قيدًا جديدًا.',
                );
              },
            ),
          ],
        ),
        trailing: Text(
          currency?.format(amount) ?? '$amount ${row['currency'] ?? ''}',
        ),
        isThreeLine: true,
      ),
    );
  }

  Widget _auditCard(BuildContext context, Map<String, dynamic> row) {
    final s = context.strings;
    final action = switch (row['action']) {
      'inventory.received' => s.auditInventoryReceived,
      'inventory.adjusted' => s.auditInventoryAdjusted,
      'inventory.warehouse_created' => s.auditWarehouseCreated,
      _ => (row['action'] ?? '').toString(),
    };
    final document = row['receipt_number'] ?? '';
    return Card(
      child: ListTile(
        leading: const Icon(Icons.history),
        title: Text(action),
        subtitle: Text(
          '${row['reference'] ?? s.adminInventory} · $document\n${s.movementTime}: ${_date(row['created_at'])} · ${s.movementActor}: ${row['actor_name'] ?? '—'}',
        ),
        trailing: Icon(
          Icons.verified_user_outlined,
          semanticLabel: s.auditRecorded,
        ),
        isThreeLine: true,
      ),
    );
  }

  String _movementLabel(AppStrings strings, String type) => switch (type) {
    'opening' => strings.movementOpening,
    'receipt' => strings.movementReceipt,
    'adjustment_in' || 'adjustment_out' => strings.movementAdjustment,
    'sale' || 'sale_reversal' => strings.movementSale,
    'sales_return' => strings.movementReturn,
    'transfer_in' || 'transfer_out' => strings.movementTransfer,
    _ => type,
  };

  String _date(Object? value) {
    final parsed = DateTime.tryParse(value?.toString() ?? '');
    return parsed?.toLocal().toString().substring(0, 16) ??
        value?.toString() ??
        '—';
  }

  Widget _retry(BuildContext context, AppStrings strings, VoidCallback retry) =>
      TextButton.icon(
        onPressed: retry,
        icon: const Icon(Icons.refresh),
        label: Text(strings.retry),
      );
}
