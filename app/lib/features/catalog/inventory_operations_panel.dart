import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/localization/app_strings.dart';
import '../../core/widgets/metadata_context.dart';
import '../../core/database/local_database.dart';
import '../../core/session/session_providers.dart';
import 'inventory_command_attempt.dart';
import 'inventory_review_dialog.dart';
import '../../core/routing/app_preferences.dart';
import 'catalog_repository.dart';
import 'inventory_admin_repository.dart';
import 'inventory_movement_dialog.dart';
import 'inventory_movement_models.dart';
import 'package:app/core/widgets/status_snack.dart';

class InventoryOperationsPanel extends ConsumerStatefulWidget {
  const InventoryOperationsPanel({
    super.key,
    required this.companyId,
    required this.warehouseId,
  });
  final String companyId;
  final String warehouseId;
  @override
  ConsumerState<InventoryOperationsPanel> createState() =>
      _InventoryOperationsPanelState();
}

class _InventoryOperationsPanelState
    extends ConsumerState<InventoryOperationsPanel> {
  bool _busy = false, _reviewing = false;
  final _attempt = InventoryCommandAttempt();
  @override
  void dispose() {
    _attempt.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final barrier = ref.watch(
      inventoryReviewBarrierProvider(
        WarehouseInventoryScope(widget.companyId, widget.warehouseId),
      ),
    );
    final blocked =
        barrier.isLoading || barrier.hasError || barrier.asData?.value != false;
    return Wrap(
      spacing: 10,
      runSpacing: 8,
      children: [
        if (_attempt.reviewRequired || blocked)
          const Text(
            'جارٍ فحص سجل المحاولات أو توجد حركة تحتاج مراجعة؛ لا يُسمح بمفتاح بديل. راجع السجل الأصلي والمزامنة. المسودة وpending ليستا رصيدًا رسميًا.',
          ),
        TextButton.icon(
          onPressed: _busy || _reviewing ? null : _showAttemptReview,
          icon: const Icon(Icons.fact_check_outlined),
          label: Text(
            context.strings.isArabic
                ? 'مراجعة المحاولات — للقراءة فقط'
                : 'Review attempts — read only',
          ),
        ),
        FilledButton.tonalIcon(
          onPressed: _busy || _reviewing || _attempt.blocked || blocked
              ? null
              : () => _start(receipt: true),
          icon: const Icon(Icons.move_to_inbox_outlined),
          label: Text(context.strings.receiveStock),
        ),
        FilledButton.tonalIcon(
          onPressed: _busy || _reviewing || _attempt.blocked || blocked
              ? null
              : () => _start(receipt: false),
          icon: const Icon(Icons.tune),
          label: Text(context.strings.adjustStock),
        ),
      ],
    );
  }

  Future<void> _showAttemptReview() async {
    if (_busy || _reviewing) return;
    final company = widget.companyId, warehouse = widget.warehouseId;
    final repository = ref.read(inventoryAdminRepositoryProvider);
    final pinned = pinMetadataContext(ref, company);
    bool current() {
      try {
        return mounted &&
            pinned() &&
            widget.companyId == company &&
            widget.warehouseId == warehouse &&
            !ref.read(sessionProvider).isLoading &&
            !ref.read(sessionProvider).hasError &&
            !ref.read(localDatabaseProvider).isLoading &&
            !ref.read(localDatabaseProvider).hasError &&
            ref
                    .read(sessionProvider)
                    .asData
                    ?.value
                    ?.hasPermissionFor(company, 'inventory:write') ==
                true &&
            identical(repository, ref.read(inventoryAdminRepositoryProvider));
      } catch (_) {
        return false;
      }
    }

    if (!current()) return;
    setState(() => _reviewing = true);
    try {
      final snapshot = await repository.reviewInventoryAttempts(
        company,
        warehouse,
      );
      if (!mounted || !current()) return;
      await showDialog<void>(
        context: context,
        builder: (_) => Consumer(
          builder: (context, dialogRef, _) {
            // Rebuild and redact immediately on session/company/provider changes.
            dialogRef.watch(sessionProvider);
            dialogRef.watch(localDatabaseProvider);
            dialogRef.watch(selectedCompanyProvider);
            dialogRef.watch(networkSettingsProvider);
            dialogRef.watch(dioProvider);
            return InventoryReviewDialog(
              snapshot: snapshot,
              current: current(),
              arabic: context.strings.isArabic,
            );
          },
        ),
      );
    } catch (_) {
      if (mounted && current()) {
        showAutoSnack(context, context.strings.isArabic
                  ? 'تعذر فحص المحاولات؛ البيانات الأصلية باقية. لم يتغير الحجز أو الاتصال.'
                  : 'Inspection unavailable; original records remain. No hold or connectivity changed.',);
      }
    } finally {
      if (mounted) {
        ref.invalidate(
          inventoryReviewBarrierProvider(
            WarehouseInventoryScope(company, warehouse),
          ),
        );
        setState(() => _reviewing = false);
      }
    }
  }

  Future<void> _start({required bool receipt}) async {
    if (_busy ||
        _reviewing ||
        _attempt.blocked ||
        ref
                .read(
                  inventoryReviewBarrierProvider(
                    WarehouseInventoryScope(
                      widget.companyId,
                      widget.warehouseId,
                    ),
                  ),
                )
                .asData
                ?.value !=
            false) {
      return;
    }
    final company = widget.companyId, warehouse = widget.warehouseId;
    final repository = ref.read(inventoryAdminRepositoryProvider);
    final pinned = pinMetadataContext(ref, company);
    bool current() =>
        mounted &&
        pinned() &&
        widget.companyId == company &&
        widget.warehouseId == warehouse &&
        !ref.read(localDatabaseProvider).isLoading &&
        !ref.read(sessionProvider).isLoading &&
        ref
                .read(sessionProvider)
                .asData
                ?.value
                ?.hasPermissionFor(company, 'inventory:write') ==
            true &&
        identical(repository, ref.read(inventoryAdminRepositoryProvider));
    if (!mounted || !current()) return;
    setState(() => _busy = true);
    final strings = context.strings;
    try {
      final variants = await ref.read(stockVariantsProvider(company).future);
      if (!mounted || !current()) return;
      if (variants.isEmpty) {
        showAutoSnack(context, strings.empty);
        return;
      }
      final currencies = await ref.read(currenciesProvider.future);
      if (!mounted || !current()) return;
      final companies = await ref.read(companiesProvider.future);
      if (!mounted || !current()) return;
      final functionalCurrency = companies
          .where((company) => company.id == widget.companyId)
          .firstOrNull
          ?.currency;
      final unit = currencies
          .where((item) => item.code == functionalCurrency)
          .firstOrNull;
      if (unit == null || functionalCurrency == null) {
        throw StateError('inventory_currency_unverified');
      }
      final draft = await showStockMovementDialog(
        context,
        variants: variants,
        currency: unit,
        receipt: receipt,
        searchVariants: (query) async {
          if (!current()) throw StateError('inventory_command_context_changed');
          final rows = await repository.stockVariants(company, query: query);
          if (!current()) throw StateError('inventory_command_context_changed');
          return rows;
        },
      );
      if (draft == null || !mounted || !current()) return;
      final label = draft.receipt
          ? (draft.receiptType == 'opening'
                ? strings.openingStock
                : strings.purchaseReceipt)
          : (draft.direction == 'increase'
                ? strings.increaseStock
                : strings.decreaseStock);
      final costText = draft.unitCostMinor == null
          ? strings.decreaseCostNote
          : unit.format(draft.unitCostMinor!);
      final movementDetails = draft.receipt
          ? draft.receiptLines
                .map(
                  (line) =>
                      '${line.variantLabel} × ${line.quantity} · ${unit.format(line.unitCostMinor)}',
                )
                .join('\n')
          : '${draft.variantLabel} × ${draft.quantity} · ${strings.stockUnitCost}: $costText';
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(strings.confirmStockMovement),
          content: Text('$label\n${draft.reference}\n$movementDetails'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: Text(strings.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(strings.save),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted || !current()) return;
      await _post(
        draft,
        company,
        warehouse,
        functionalCurrency,
        repository,
        current,
      );
    } catch (error) {
      if (!mounted || !current()) return;
      final status = error is DioException ? error.response?.statusCode : null;
      final message = status == 403
          ? strings.permissionDenied
          : status == 409
          ? strings.operationConflict
          : strings.networkError;
      showAutoSnack(context, message);
    } finally {
      if (mounted) {
        ref.invalidate(
          inventoryReviewBarrierProvider(
            WarehouseInventoryScope(company, warehouse),
          ),
        );
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _post(
    StockMovementDraft draft,
    String company,
    String warehouse,
    String currency,
    InventoryAdminRepository repository,
    bool Function() current,
  ) async {
    final strings = context.strings;
    try {
      final outcome = await _attempt.run(
        company: company,
        warehouse: warehouse,
        variant: draft.receipt ? null : draft.variantId,
        currency: currency,
        receipt: draft.receipt,
        data: draft.toJson(),
        newKey: newInventoryIdempotencyKey,
        isCurrent: current,
        send: (key, wire) => draft.receipt
            ? repository.receiveStock(company, warehouse, wire, key)
            : repository.adjustStock(
                company,
                warehouse,
                draft.variantId,
                wire,
                key,
              ),
      );
      if (!mounted || !current() || outcome == null) return;
      if (outcome == InventoryCommandOutcome.posted) {
        ref.invalidate(inventoryValuationProvider(company));
        final scope = WarehouseInventoryScope(company, warehouse);
        ref.invalidate(inventoryMovementsProvider(scope));
        ref.invalidate(inventoryAuditProvider(scope));
      }
      final message = switch (outcome) {
        InventoryCommandOutcome.posted => strings.stockMovementSaved,
        InventoryCommandOutcome.pending => 'النتيجة معلقة وتتطلب ترحيلًا خادميًا؛ لم يُعتمد تغير الرصيد. احتُفظ بمفتاح المحاولة للمراجعة دون إعادة إرسال تلقائية.',
        InventoryCommandOutcome.unpostedLocal => 'حُفظت كمسودة محلية غير مرحلة؛ لم يتغير الرصيد الرسمي ولم تُرسل للخادم. احتُفظ بمفتاح المحاولة للمراجعة.',
      };
      showAutoSnack(context, message);
    } catch (_) {
      if (!mounted) return;
      showAutoSnack(context, 'لم يُتحقق من ترحيل الحركة؛ لا تُنشئ مفتاحًا أو حركة بديلة. راجع السجل الأصلي والمزامنة أولًا.',);
    }
  }
}
