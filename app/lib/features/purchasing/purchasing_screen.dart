import '../../core/widgets/header_tools.dart';
import '../../core/widgets/status_snack.dart';
import '../../core/widgets/currency_selector.dart';
import '../../core/formatting/financial_numbers.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/localization/app_strings.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../catalog/catalog_repository.dart';
import 'purchasing_repository.dart';
import 'purchasing_operation_dialog.dart';
import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/printing/snapshot_document_action.dart';
import '../../core/printing/record_print_projection.dart';

import 'package:go_router/go_router.dart';

part 'purchase_order_dialog.dart';
part 'purchasing_statement.dart';

bool isPurchaseOrderAwaitingApprovalStatus(String? status) =>
    status == 'pending_approval' || status == 'submitted';

class PurchasingScreen extends ConsumerStatefulWidget {
  const PurchasingScreen({super.key});
  @override
  ConsumerState<PurchasingScreen> createState() => _PurchasingScreenState();
}

class _PurchasingScreenState extends ConsumerState<PurchasingScreen> {
  String? _supplierId;
  Map<String, dynamic>? _statement;
  bool _loadingStatement = false;
  int _statementGeneration = 0;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    ref.listen(selectedCompanyProvider, (previous, next) {
      if (previous != next) {
        setState(() {
          _statementGeneration++;
          _statement = null;
          _supplierId = null;
          _loadingStatement = false;
        });
      }
    });
    ref.listen(sessionProvider, (previous, next) {
      if (!identical(previous?.asData?.value, next.asData?.value)) {
        setState(() {
          _statementGeneration++;
          _statement = null;
          _loadingStatement = false;
        });
      }
    });
    final session = ref.watch(sessionProvider).asData?.value;
    final companyId = ref.watch(selectedCompanyProvider);
    final companies = ref.watch(companiesProvider);
    if (session == null) {
      return Scaffold(
        appBar: AppBar(
          actions: const [HeaderTools()],
          title: Text(s.purchasing),
        ),
        body: Center(child: Text(s.signIn)),
      );
    }
    final canWrite =
        companyId != null &&
        session.hasPermissionFor(companyId, 'purchasing:write');
    final canApprove =
        companyId != null &&
        session.hasPermissionFor(companyId, 'marketplace:approve');
    final canRead = companyId == null
        ? session.hasPermissionInAnyCompany('purchasing:write') ||
              session.hasPermissionInAnyCompany('marketplace:approve')
        : canWrite || canApprove;
    if (!canRead) {
      return Scaffold(
        appBar: AppBar(
          actions: const [HeaderTools()],
          title: Text(s.purchasing),
        ),
        body: Center(child: Text(s.permissionDenied)),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(s.purchasing),
        actions: [
          const HeaderTools(),
          if (companyId != null && canWrite)
            IconButton(
              tooltip: 'فاتورة مشتريات',
              icon: const Icon(Icons.receipt_long),
              onPressed: () => context.push('/admin/purchasing/invoice/new'),
            ),
        ],
      ),
      floatingActionButton: companyId == null || !canWrite
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _createOrder(companyId),
              icon: const Icon(Icons.add_shopping_cart),
              label: Text(s.createPurchaseOrder),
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
              initialValue: items.any((item) => item.id == companyId)
                  ? companyId
                  : null,
              decoration: InputDecoration(labelText: s.selectCompany),
              items: items
                  .where(
                    (item) =>
                        session.hasPermissionFor(item.id, 'purchasing:write') ||
                        session.hasPermissionFor(
                          item.id,
                          'marketplace:approve',
                        ),
                  )
                  .map(
                    (item) => DropdownMenuItem(
                      value: item.id,
                      child: Text(
                        '${item.nameFor(s.isArabic)} · ${item.currency}',
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                ref.read(selectedCompanyProvider.notifier).select(value);
                setState(() {
                  _supplierId = null;
                  _statement = null;
                });
              },
            ),
          ),
          const SizedBox(height: 16),
          if (companyId == null)
            Text(s.selectCompany)
          else ...[
            Text(
              s.purchaseOrders,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            ref
                .watch(purchaseOrdersProvider(companyId))
                .when(
                  loading: () => const LinearProgressIndicator(),
                  error: (_, _) => TextButton(
                    onPressed: () =>
                        ref.invalidate(purchaseOrdersProvider(companyId)),
                    child: Text(s.retry),
                  ),
                  data: (orders) => orders.isEmpty
                      ? Text(s.empty)
                      : Column(
                          children: [
                            for (final order in orders)
                              _OrderCard(
                                order: order,
                                onOpen: () => context.push(
                                  '/admin/purchasing/invoice/${order['id']}',
                                ),
                                onAction: (action) => _runTransition(
                                  companyId,
                                  order['id'].toString(),
                                  action,
                                ),
                                onOperation: (action) => _runOperation(
                                  companyId,
                                  order['id'].toString(),
                                  action,
                                ),
                                canWrite: canWrite,
                                canApprove: canApprove,
                              ),
                          ],
                        ),
                ),
            if (canWrite) ...[
              const SizedBox(height: 24),
              Text(
                s.supplierStatement,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              ref
                  .watch(purchasingPartnersProvider(companyId))
                  .when(
                    loading: () => const LinearProgressIndicator(),
                    error: (_, _) => TextButton(
                      onPressed: () =>
                          ref.invalidate(purchasingPartnersProvider(companyId)),
                      child: Text(s.retry),
                    ),
                    data: (partners) => partners.isEmpty
                        ? Text(s.noSuppliers)
                        : DropdownButtonFormField<String>(
                            key: ValueKey('$companyId:$_supplierId'),
                            initialValue:
                                partners.any((row) => row['id'] == _supplierId)
                                ? _supplierId
                                : null,
                            decoration: InputDecoration(
                              labelText: s.selectSupplier,
                            ),
                            items: partners
                                .map(
                                  (row) => DropdownMenuItem(
                                    value: row['id'].toString(),
                                    child: Text(
                                      row['display_name']?.toString() ??
                                          row['id'].toString(),
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: (value) {
                              setState(() {
                                _supplierId = value;
                                _statement = null;
                                _statementGeneration++;
                                _loadingStatement = false;
                              });
                              if (value != null) {
                                _loadStatement(companyId, value);
                              }
                            },
                          ),
                  ),
              if (_loadingStatement)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: LinearProgressIndicator(),
                ),
              if (_statement != null && _supplierId != null) ...[
                SnapshotDocumentAction(
                  companyId: companyId,
                  documentId: 'supplier-$_supplierId',
                  scopeKey: '$_statementGeneration',
                  label: 'معاينة كشف المورد',
                  canRead: (r) =>
                      r.read(selectedCompanyProvider) == companyId &&
                      (r
                                  .read(sessionProvider)
                                  .asData
                                  ?.value
                                  ?.hasPermissionFor(
                                    companyId,
                                    'purchasing:write',
                                  ) ==
                              true ||
                          r
                                  .read(sessionProvider)
                                  .asData
                                  ?.value
                                  ?.hasPermissionFor(
                                    companyId,
                                    'marketplace:approve',
                                  ) ==
                              true),
                  snapshot: (r) => _supplierPrint(
                    LocalEntityStore(
                      r.read(localDatabaseProvider).requireValue,
                    ),
                    companyId,
                    _supplierId!,
                    _statement!,
                  ),
                ),
                _StatementView(statement: _statement!),
              ],
            ],
          ],
        ],
      ),
    );
  }

  void _updateStatement(VoidCallback change) => setState(change);

  Future<void> _createOrder(String companyId) async {
    final candidates = ref
        .read(companiesProvider)
        .asData
        ?.value
        .where((company) => company.id == companyId)
        .toList();
    final currency = candidates?.length == 1
        ? candidates!.single.currency
        : null;
    final result = await showPurchaseOrderDialog(
      context,
      initialCurrency: currency,
    );
    if (result == null || !mounted) return;
    try {
      await ref
          .read(purchasingRepositoryProvider)
          .create(
            companyId: companyId,
            supplierPartnerId: result['supplierPartnerId'] as String,
            currency: result['currency'] as String,
            idempotencyKey: 'purchase-${DateTime.now().microsecondsSinceEpoch}',
            lines: [result['line'] as Map<String, dynamic>],
          );
      ref.invalidate(purchaseOrdersProvider(companyId));
      if (mounted) {
        showStatusSnack(
          context,
          context.strings.actionSucceeded,
          status: SnackStatus.success,
        );
      }
    } catch (_) {
      if (mounted) {
        showStatusSnack(
          context,
          context.strings.networkError,
          status: SnackStatus.error,
        );
      }
    }
  }

  Future<void> _runTransition(
    String companyId,
    String orderId,
    String action,
  ) async {
    try {
      await ref
          .read(purchasingRepositoryProvider)
          .transition(companyId: companyId, orderId: orderId, action: action);
      ref.invalidate(purchaseOrdersProvider(companyId));
      if (mounted) {
        showAutoSnack(context, context.strings.actionSucceeded);
      }
    } catch (error) {
      if (mounted) {
        showAutoSnack(context, error is PurchaseApprovalOfflineException
                  ? context.strings.networkError
                  : context.strings.operationConflict,);
      }
    }
  }

  Future<void> _runOperation(
    String companyId,
    String orderId,
    String action,
  ) async {
    final body = await showPurchasingOperationDialog(context, action: action);
    if (body == null) return;
    try {
      final repository = ref.read(purchasingRepositoryProvider);
      if (action == 'receive') {
        await repository.receive(
          companyId: companyId,
          orderId: orderId,
          body: body,
        );
      } else if (action == 'return') {
        await repository.returnGoods(
          companyId: companyId,
          orderId: orderId,
          body: body,
        );
      } else {
        await repository.pay(
          companyId: companyId,
          orderId: orderId,
          body: body,
        );
      }
      ref.invalidate(purchaseOrdersProvider(companyId));
      if (mounted) {
        showAutoSnack(context, context.strings.actionSucceeded);
      }
    } catch (_) {
      if (mounted) {
        showAutoSnack(context, context.strings.operationConflict);
      }
    }
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({
    required this.order,
    required this.onAction,
    required this.onOperation,
    required this.onOpen,
    required this.canWrite,
    required this.canApprove,
  });
  final Map<String, dynamic> order;
  final ValueChanged<String> onAction;
  final ValueChanged<String> onOperation;
  final VoidCallback onOpen;
  final bool canWrite;
  final bool canApprove;
  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      onTap: onOpen,
      leading: const Icon(Icons.local_shipping_outlined),
      title: Text(
        '${order['order_number'] ?? order['id'] ?? ''} · ${order['supplier_name'] ?? ''}',
      ),
      subtitle: Text('${order['status'] ?? ''} · ${order['currency'] ?? ''}'),
      trailing: PopupMenuButton<String>(
        onSelected: (action) {
          if (action == 'receive' || action == 'return' || action == 'pay') {
            onOperation(action);
          } else {
            onAction(action);
          }
        },
        itemBuilder: (context) => [
          if (canWrite && order['status'] == 'draft')
            PopupMenuItem(
              value: 'submit',
              child: Text(context.strings.submitForApproval),
            ),
          if (canApprove &&
              isPurchaseOrderAwaitingApprovalStatus(
                order['status']?.toString(),
              ))
            PopupMenuItem(
              value: 'approve',
              child: Text(context.strings.approve),
            ),
          if (canWrite && order['status'] == 'approved')
            PopupMenuItem(
              value: 'order',
              child: Text(context.strings.markOrdered),
            ),
          if (canWrite &&
              (order['status'] == 'ordered' ||
                  order['status'] == 'partially_received'))
            PopupMenuItem(
              value: 'receive',
              child: Text(context.strings.receive),
            ),
          if (canWrite &&
              (order['status'] == 'received' ||
                  order['status'] == 'partially_received'))
            PopupMenuItem(
              value: 'return',
              child: Text(context.strings.returnGoods),
            ),
          if (canWrite &&
              (order['status'] == 'received' ||
                  order['status'] == 'partially_received'))
            PopupMenuItem(
              value: 'pay',
              child: Text(context.strings.paySupplier),
            ),
        ],
      ),
    ),
  );
}
