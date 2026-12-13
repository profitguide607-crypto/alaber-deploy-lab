import 'store_engine.dart';

/// رد المساعد: نص جاهز للإرسال + هل يحتاج تحويلاً لموظف.
class AssistantReply {
  const AssistantReply({
    required this.text,
    this.handoff = false,
    this.topic = 'general',
  });

  final String text;
  final bool handoff;
  final String topic;

  Map<String, dynamic> toJson() =>
      <String, dynamic>{'text': text, 'handoff': handoff, 'topic': topic};
}

/// مساعد المتجر: يجيب من قاعدة البيانات المحلية نفسها (سعر، توفّر، حالة طلب،
/// شحن) بلا أي مفتاح خارجي. قناة الإرسال (واتساب/ميتا) تُمرَّر كدالة خارجية،
/// فإن لم تُمرَّر يبقى الرد داخل التطبيق — لا ادّعاء بإرسال حقيقي.
class StoreAssistant {
  StoreAssistant(this.engine, {this.sendOutbound});

  final StoreEngine engine;

  /// قناة خارجية اختيارية: (رقم، نص) → معرّف الرسالة أو null عند الفشل.
  final Future<String?> Function(String to, String body)? sendOutbound;

  bool get outboundConfigured => sendOutbound != null;

  AssistantReply reply(
    String question, {
    required String companyId,
    required String warehouseId,
    String? orderId,
  }) {
    final String q = question.trim().toLowerCase();
    if (q.isEmpty) {
      return const AssistantReply(text: 'كيف أساعدك؟ اسألني عن سعر منتج أو توفّره أو حالة طلبك.');
    }

    // حالة طلب
    if (orderId != null && (q.contains('طلب') || q.contains('order'))) {
      final Map<String, dynamic>? order = engine.store.get('order', orderId);
      if (order != null) {
        final int total = (order['total'] as num?)?.toInt() ?? 0;
        final int collected = (order['collected'] as num?)?.toInt() ?? 0;
        return AssistantReply(
          topic: 'order',
          text: 'طلبك $orderId بإجمالي $total ر.ي، المحصّل $collected ر.ي، '
              'الحالة: ${order['status']}.',
        );
      }
    }

    // سعر / توفّر منتج
    final List<Map<String, dynamic>> store = engine.storefront(
      companyId: companyId,
      warehouseId: warehouseId,
    );
    for (final Map<String, dynamic> row in store) {
      final String name = row['name'].toString();
      if (name.isEmpty || !q.contains(name.toLowerCase())) continue;
      final int price = (row['price'] as num?)?.toInt() ?? 0;
      final bool available = row['available'] == true;
      return AssistantReply(
        topic: 'product',
        text: '$name بسعر $price ر.ي — ${available ? 'متوفر الآن' : 'غير متوفر حالياً'} .',
      );
    }

    // شحن
    if (q.contains('شحن') || q.contains('توصيل') || q.contains('delivery')) {
      return const AssistantReply(
        topic: 'shipping',
        text: 'التوصيل متاح داخل مناطق التغطية، ويُحصَّل مبلغ الفاتورة كاملاً عند التسليم.',
      );
    }

    return AssistantReply(
      topic: 'handoff',
      handoff: true,
      text: 'سأوصّل سؤالك للمسؤول وسيعود إليك بأسرع وقت.',
    );
  }

  /// إرسال فعلي عبر القناة المُمرَّرة. يعيد null إن لم تُضبط القناة،
  /// ولا يدّعي نجاحاً في هذه الحالة.
  Future<String?> deliver(String to, String body) async {
    final Future<String?> Function(String, String)? channel = sendOutbound;
    if (channel == null) return null;
    return channel(to, body);
  }
}
