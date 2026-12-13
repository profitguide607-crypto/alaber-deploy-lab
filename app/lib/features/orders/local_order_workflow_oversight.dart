part of 'local_order_workflow.dart';

/// R159: الإشعارات الرقابية للإدارة على مراحل الطلب والتحصيل — تُوجَّه
/// لكل مالك مساحة عمل بمعرفات حتمية تمنع التكرار، دون مساس بإشعارات
/// العملاء القائمة (owner_account_id) ولا بسجل التدقيق.
extension _OrderOversight on _LocalOrderWorkflowImplementation {
  void notifyOversightStage(
    LocalEntityStore store,
    String company,
    String orderId,
    String to,
    SessionUser actor, {
    Map<String, dynamic>? order,
  }) {
    const stageAr = {
      'approved': 'تم اعتماد الطلب',
      'rejected': 'تم رفض الطلب',
      'preparing': 'بدأ تجهيز الطلب',
      'shipped': 'انتقل الطلب إلى التوصيل',
      'delivered': 'تم تسليم الطلب',
      'cancelled': 'أُلغي الطلب',
    };
    const stageEn = {
      'approved': 'Order approved',
      'rejected': 'Order rejected',
      'preparing': 'Order preparation started',
      'shipped': 'Order out for delivery',
      'delivered': 'Order delivered',
      'cancelled': 'Order cancelled',
    };
    final row = order ?? const <String, dynamic>{};
    putOversightNotifications(
      store,
      OversightEvent(
        kind: 'order-status',
        companyId: company,
        entityId: orderId,
        titleAr: stageAr[to] ?? 'تحديث الطلب',
        titleEn: stageEn[to] ?? 'Order update',
        bodyAr: 'الطلب ${row['order_number'] ?? orderId}: ${stageAr[to] ?? to}',
        bodyEn: 'Order ${row['order_number'] ?? orderId}: ${stageEn[to] ?? to}',
        actionPath: '/orders/${Uri.encodeComponent(orderId)}',
        actorId: actor.id,
        actorName: actor.displayName ?? actor.id,
        orderNumber: '${row['order_number'] ?? orderId}',
        customerName: '${row['customer_name'] ?? ''}',
        stage: to,
      ),
    );
  }

  void notifyOversightPayment(
    LocalEntityStore store,
    String company,
    String orderId,
    int amount,
    SessionUser actor, {
    Map<String, dynamic>? order,
  }) {
    final row = order ?? const <String, dynamic>{};
    putOversightNotifications(
      store,
      OversightEvent(
        kind: 'payment-collected',
        companyId: company,
        entityId: orderId,
        titleAr: 'تسجيل دفعة',
        titleEn: 'Payment received',
        bodyAr:
            'سُجلت دفعة على الطلب ${row['order_number'] ?? orderId} بمبلغ $amount',
        bodyEn:
            'A payment of $amount was recorded on order ${row['order_number'] ?? orderId}',
        actionPath: '/orders/${Uri.encodeComponent(orderId)}',
        actorId: actor.id,
        actorName: actor.displayName ?? actor.id,
        orderNumber: '${row['order_number'] ?? orderId}',
        customerName: '${row['customer_name'] ?? ''}',
        stage: 'payment',
      ),
    );
  }
}
