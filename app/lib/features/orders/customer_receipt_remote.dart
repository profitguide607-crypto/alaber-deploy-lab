import 'package:dio/dio.dart';

import '../../core/database/local_entity_store.dart';
import '../../core/database/local_database.dart';

class CustomerReceiptRemote {
  CustomerReceiptRemote(this.store, this.dio);
  final LocalEntityStore store;
  final Dio dio;
  Future<bool> submit({
    required String scope,
    required Map<String, dynamic> order,
    required String mode,
    required String undertaking,
    required bool networkAllowed,
  }) {
    return store.database.guardDeferredWrites(() async {
      final id = '${order['id']}';
      final operationId = LocalEntityStore.scopedId(
        scope,
        'customer-receipt:$id',
      );
      final payload = {
        ...order,
        'companyId': order['company_id'],
        'orderId': id,
        'sync_action': 'customer_receipt',
        'receipt_mode': mode,
        'undertaking': undertaking.trim(),
        'receipt_pending': true,
      };
      store.putAndQueue(
        type: 'order',
        id: id,
        scope: scope,
        payload: payload,
        operationId: operationId,
        requestHash: '$id:$mode:${undertaking.trim()}',
        operation: 'update',
      );
      if (!networkAllowed) return false;
      try {
        await dio.post<Map<String, dynamic>>(
          '/orders/${Uri.encodeComponent(id)}/receipt',
          data: {'mode': mode, 'undertaking': undertaking.trim()},
        );
        store.database.markSyncResult(operationId, status: 'applied');
        store.put(
          type: 'order',
          id: id,
          scope: scope,
          payload: {...order, 'status': 'delivered', 'receipt_pending': false},
        );
        try {
          final refreshed = (await dio.get<Map<String, dynamic>>(
            '/orders/${Uri.encodeComponent(id)}',
          )).data;
          if (refreshed != null) {
            store.put(type: 'order', id: id, scope: scope, payload: refreshed);
          }
        } on DioException {
          /* explicit server acknowledgement already succeeded */
        }
        return true;
      } on DioException catch (e) {
        if (e.response == null) return false;
        store.database.markSyncResult(
          operationId,
          status: 'conflict',
          error: 'Receipt requires review',
        );
        rethrow;
      }
    });
  }
}
