import '../../core/database/local_entity_store.dart';

/// R159: الإشعارات الرقابية للإدارة — تُوجَّه لكل مالك مساحة عمل مهما كان
/// منفّذ العملية (حتى المدير نفسه)، بمعرّفات حتمية تمنع التكرار، ومنفصلة
/// عن إشعارات العملاء (recipient_id = صاحب الطلب). اسم المنفّذ يُحفظ ضمن
/// تفاصيل الحدث، وسجل التدقيق audit_event يبقى كما هو دون تغيير.
class OversightEvent {
  const OversightEvent({
    required this.kind,
    required this.companyId,
    required this.entityId,
    required this.titleAr,
    required this.titleEn,
    required this.bodyAr,
    required this.bodyEn,
    this.actionPath,
    this.actorId,
    this.actorName,
    this.orderNumber,
    this.customerName,
    this.stage,
  });
  final String kind, companyId, entityId;
  final String titleAr, titleEn, bodyAr, bodyEn;
  final String? actionPath, actorId, actorName, orderNumber, customerName, stage;
}

/// يكتب صف إشعار لكل مالك مساحة عمل في الشركة. المعرّف مشتق من
/// (النوع، الكيان، المرحلة، المالك) فلا يتكرر الإشعار عند إعادة المحاولة.
void putOversightNotifications(LocalEntityStore store, OversightEvent event) {
  final owners = store
      .list('session_user')
      .whereType<Map<String, dynamic>>()
      .where(
        (u) =>
            u['is_workspace_owner'] == 1 || u['is_workspace_owner'] == true,
      )
      .map((u) => '${u['id']}')
      .toSet();
  final now = DateTime.now().toUtc().toIso8601String();
  for (final owner in owners) {
    final id = 'oversight:${event.kind}:${event.entityId}:${event.stage ?? 'x'}:$owner';
    if (store.get('notification', '${event.companyId}:$id') != null) continue;
    store.put(
      type: 'notification',
      id: '${event.companyId}:$id',
      payload: {
        'id': id,
        '_company': event.companyId,
        'company_id': event.companyId,
        'recipient_id': owner,
        'type': 'management_oversight',
        'entity_type': 'order',
        'entity_id': event.entityId,
        'title_ar': event.titleAr,
        'title_en': event.titleEn,
        'body_ar': event.bodyAr,
        'body_en': event.bodyEn,
        'action_path': event.actionPath,
        'status': 'unread',
        'created_at': now,
        'actor_id': event.actorId,
        'actor_name': event.actorName,
        'order_number': event.orderNumber,
        'customer_name': event.customerName,
        'stage': event.stage,
      },
    );
  }
}
