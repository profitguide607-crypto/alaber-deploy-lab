/// Public copy only. Never expose stored protocol/status identifiers as UI text.
String guestLinkStatusLabel(Object? status, {required bool arabic}) {
  return switch (status) {
    'pending' => arabic ? 'بانتظار الاتصال' : 'Waiting for connection',
    'sending' => arabic ? 'جارٍ إرسال الطلب' : 'Sending request',
    'applied' => arabic ? 'تم استلام الطلب' : 'Request received',
    'failed' => arabic ? 'تعذر إرسال الطلب' : 'Could not send request',
    'conflict' || 'dead_letter' => arabic ? 'بحاجة إلى مراجعة' : 'Needs review',
    _ => arabic ? 'لم يتأكد الربط بعد' : 'Link not confirmed yet',
  };
}
