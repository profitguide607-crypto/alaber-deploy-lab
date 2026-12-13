import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import 'order_local_persistence.dart';
import '../accounting/collection_agents.dart';

/// Persistence adapter for the existing scoped order. Authorization is enforced
/// by LocalOrderWorkflow before this adapter is called.
abstract final class OrderRouting {
  static const collectorKey = 'collector_account';
  static const driverKey = 'driver_account';
  static const cashKey = 'cash_account';
  static const holdKey = 'invoice_hold';

  static List<Map<String, dynamic>> agentAccounts(
    LocalEntityStore store,
    String company,
    String prefix,
  ) => AgentAccounts.accounts(store, company, prefix);

  static const cashRoles = <String>{
    'cash_drawer',
    'bank_1',
    'bank_2',
    'wallet_1',
    'wallet_2',
    'wallet_3',
    'cod_collection',
  };

  static List<Map<String, dynamic>> cashAccounts(
    LocalEntityStore store,
    String company,
  ) {
    final rows = store
        .list('ledger_account')
        .where(
          (r) =>
              (r['_company'] ?? r['company_id']) == company &&
              cashRoles.contains(r['role']) &&
              _postingAsset(r),
        )
        .toList();
    rows.sort((a, b) => '${a['code']}'.compareTo('${b['code']}'));
    return rows;
  }

  static ({String entityId, Map<String, dynamic> row}) resolve(
    LocalEntityStore store,
    String company,
    String id,
  ) {
    final matches = <({String entityId, Map<String, dynamic> row})>[];
    for (final record in store.database.entityRecords('order')) {
      if (record['deleted'] == 1) continue;
      final entityId = '${record['entity_id']}';
      final row = store.get('order', entityId);
      if (row?['id'] == id &&
          (row?['company_id'] ?? row?['_company']) == company) {
        matches.add((entityId: entityId, row: row!));
      }
    }
    if (matches.length != 1) {
      throw StateError(
        matches.isEmpty ? 'order_not_found' : 'duplicate_order_requires_review',
      );
    }
    return matches.single;
  }

  static void assign(
    LocalEntityStore store,
    String company,
    String orderId, {
    String? collectorRole,
    String? driverRole,
    String? cashRole,
    String? actor,
  }) {
    final found = resolve(store, company, orderId);
    for (final item in [
      (collectorRole, 'collector_'),
      (driverRole, 'driver_'),
      (cashRole, ''),
    ]) {
      final role = item.$1;
      if (role == null || role.isEmpty) continue;
      if ((item.$2.isNotEmpty && !role.startsWith(item.$2)) ||
          (item.$2.isEmpty && !cashRoles.contains(role))) {
        throw StateError('routing_account_invalid');
      }
      final accounts = store
          .list('ledger_account')
          .where(
            (r) =>
                (r['_company'] ?? r['company_id']) == company &&
                r['role'] == role &&
                _postingAsset(r),
          )
          .toList();
      if (accounts.length != 1) throw StateError('routing_account_invalid');
    }
    final now = DateTime.now().toUtc();
    final updated = {
      ...found.row,
      collectorKey: ?collectorRole,
      driverKey: ?driverRole,
      cashKey: ?cashRole,
      'routing_updated_at': now.toIso8601String(),
    };
    store.database.transaction(() {
      _save(store, found.entityId, updated, 'order_routing', now);
      _audit(store, company, orderId, actor, 'order_routing', now, {
        'collector': collectorRole,
        'driver': driverRole,
        'cash': cashRole,
      });
    });
  }

  /// An administrative hold blocks collection, cancellation and shipment until
  /// explicitly released. No journal or balance is changed by toggling it.
  static void hold(
    LocalEntityStore store,
    String company,
    String orderId, {
    required bool hold,
    String reason = '',
    String? actor,
  }) {
    final invoice = store.get('local_sales_invoice', '$company:$orderId');
    if (invoice == null || invoice['status'] == 'void') {
      throw StateError('invoice_required');
    }
    if (hold && reason.trim().isEmpty) throw StateError('hold_reason_required');
    final now = DateTime.now().toUtc();
    final patch = {
      holdKey: hold,
      'hold_reason': hold ? reason.trim() : '',
      'hold_at': hold ? now.toIso8601String() : '',
      'hold_released_at': hold ? '' : now.toIso8601String(),
    };
    final orders = store
        .list('order')
        .where(
          (r) =>
              r['id'] == orderId &&
              (r['company_id'] ?? r['_company']) == company,
        )
        .toList();
    final found = orders.isEmpty ? null : resolve(store, company, orderId);
    store.database.transaction(() {
      store.put(
        type: 'local_sales_invoice',
        id: '$company:$orderId',
        payload: {...invoice, ...patch},
      );
      if (found != null) {
        _save(
          store,
          found.entityId,
          {...found.row, ...patch},
          'invoice_hold',
          now,
        );
      }
      _audit(
        store,
        company,
        orderId,
        actor,
        hold ? 'invoice_hold' : 'invoice_release',
        now,
        {'reason': reason.trim()},
      );
    });
  }

  static bool isHeld(Map<String, dynamic>? row) => row?[holdKey] == true;

  static bool _postingAsset(Map<String, dynamic> row) =>
      (row['is_posting'] == 1 || row['is_posting'] == true) &&
      (row['is_active'] == 1 || row['is_active'] == true) &&
      row['account_type'] == 'asset';

  static void _save(
    LocalEntityStore store,
    String entityId,
    Map<String, dynamic> payload,
    String action,
    DateTime now,
  ) {
    // Preserve the existing scope and use the atomic queue writer. Plain put()
    // ignores writes when an older operation is pending, reporting false success.
    saveWorkflowOrder(store,
      type: 'order',
      id: '${payload['id']}',
      scope: LocalEntityStore.scopeOfId(entityId),
      payload: {...payload, 'sync_action': action},
      operation: 'update',
      operationId: '$action:$entityId:${now.microsecondsSinceEpoch}',
      requestHash: '$action:$entityId:${now.microsecondsSinceEpoch}',
    );
  }

  static void _audit(
    LocalEntityStore store,
    String company,
    String id,
    String? actor,
    String action,
    DateTime now,
    Map<String, dynamic> details,
  ) {
    store.put(
      type: 'audit_event',
      id: '$action:$company:$id:${now.microsecondsSinceEpoch}',
      payload: {
        'actor_id': actor,
        'company_id': company,
        'entity_id': id,
        'action': action,
        'at': now.toIso8601String(),
        ...details,
      },
    );
  }
}
