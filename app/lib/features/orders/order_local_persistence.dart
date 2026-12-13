import '../../core/database/local_entity_store.dart';

/// Local-only orders never enter the cloud outbox. Remote-company records keep
/// the existing atomic local-write + outbox contract.
void saveWorkflowOrder(LocalEntityStore store, {
  required String type, required String id, required Map<String,dynamic> payload,
  String? scope, required String operationId, required String requestHash,
  String operation = 'upsert',
}) {
  final company = '${payload['company_id'] ?? payload['_company']}';
  final row = store.get('company', company);
  if (row?['local_only'] == true || row?['local_only'] == 1) {
    final entityId = scope == null ? id : LocalEntityStore.scopedId(scope, id);
    final current = store.database.entityRecord(type, entityId);
    store.database.upsertEntityRecord(entityType: type, entityId: entityId,
      version: ((current?['version'] as num?)?.toInt() ?? 0) + 1, payload: payload);
  } else {
    store.putAndQueue(type: type, id: id, scope: scope, payload: payload,
      operationId: operationId, requestHash: requestHash, operation: operation);
  }
  // B3: الطلب الجديد يُشعر المستخدمين المعنيين فوراً (أولاً بأول):
  // صاحب الطلب owner_account_id إن وُجد ومختلف عن المُنشئ، والمستخدم
  // الرئيسي الوحيد للجهاز إن أمكن تحديده. القراءة تُرشيح بحسب الصلاحيات.
  if (type == 'order' && operation == 'upsert' && company.isNotEmpty) {
    final actorId = '${payload['actor_id'] ?? payload['created_by'] ?? ''}';
    final recipients = <String>{};
    final orderOwner = '${payload['owner_account_id'] ?? ''}';
    if (orderOwner.isNotEmpty && orderOwner != actorId) {
      recipients.add(orderOwner);
    }
    final owners = store
        .list('session_user')
        .whereType<Map<String, dynamic>>()
        .where(
          (u) =>
              u['is_workspace_owner'] == 1 ||
              u['is_workspace_owner'] == true,
        )
        .map((u) => '${u['id']}')
        .toSet();
    if (owners.length == 1) {
      recipients.addAll(owners.where((o) => o != actorId && o != orderOwner));
    }
    final now = DateTime.now().toUtc().toIso8601String();
    for (final recipient in recipients) {
      store.put(
        type: 'notification',
        id: '$company:order-placed:$id:$recipient',
        payload: {
          'id': 'order-placed:$id:$recipient',
          '_company': company,
          'company_id': company,
          'recipient_id': recipient,
          'type': 'order_status',
          'entity_type': 'order',
          'entity_id': id,
          'title_ar': 'طلب جديد',
          'title_en': 'New order',
          'body_ar': 'تم إنشاء طلب جديد وينتظر المعالجة.',
          'body_en': 'A new order was placed and awaits processing.',
          'action_path': '/orders/${Uri.encodeComponent(id)}',
          'status': 'unread',
          'created_at': now,
        },
      );
    }
  }
}
