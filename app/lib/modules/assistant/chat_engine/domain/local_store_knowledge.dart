Map<String, dynamic> localStoreAnswer(
  Map<String, dynamic> settings,
  String query, {
  Map<String, dynamic> product = const {},
}) {
  final q = query.toLowerCase().replaceAll(RegExp('[أإآ]'), 'ا');
  String value(String key) {
    final v = settings[key];
    return v is List
        ? v.join('، ')
        : v is String && v.trim().isNotEmpty
        ? v
        : 'غير محدد في إعدادات المتجر';
  }

  String answer =
      'اسأل عن المنتج أو الشحن أو الدفع أو الاسترجاع؛ الإجابة من إعدادات هذا المتجر فقط.';
  if (RegExp('سعر|بكم|price').hasMatch(q)) {
    answer =
        'السعر من بطاقة المنتج${settings['currency'] != null ? ' بـ ${value('currency')}' : ''}، والإجمالي النهائي من السلة بعد الشحن المعتمد. تحب أساعدك تراجع الطلب؟';
  } else if (RegExp('متوفر|موجود|available').hasMatch(q)) {
    final qty = product['available_quantity'];
    answer = qty is num && qty.isFinite
        ? qty > 0
              ? 'متوفر حسب آخر قراءة: $qty. لا حجز إلا من مسار الطلب المعتمد.'
              : 'الكمية المتاحة حاليًا صفر؛ راجع البدائل.'
        : 'التوفر غير مؤكد من البيانات الحالية؛ راجع بطاقة المنتج أو خدمة العملاء.';
  } else if (RegExp('خصم|عرض|تخفيض|discount').hasMatch(q)) {
    answer = product['approved_discount'] == true
        ? 'يوجد عرض منشور لهذا المنتج؛ راجع شروطه في البطاقة والسلة.'
        : 'لا يوجد خصم مؤكد في البيانات المتاحة. لا أعد بخصم أو شحن مجاني غير مسجل.';
  } else if (RegExp('شحن|توصيل|متى يوصل|shipping').hasMatch(q)) {
    answer =
        'داخل ${value('city')}: ${value('shippingInside')} خلال ${value('deliveryInside')}، وخارجها: ${value('shippingOutside')} خلال ${value('deliveryOutside')}. المعلومات إرشادية؛ الرسم النهائي من فئة الشحن المعتمدة في الطلب.';
  } else if (RegExp('دفع|ادفع|سداد|payment').hasMatch(q)) {
    answer =
        'طرق الدفع المنشورة: ${value('paymentMethods')}. إثبات التحويل يحتاج مراجعة؛ الدردشة لا تؤكد السداد.';
  } else if (RegExp('مكان|موقع|عنوان المتجر').hasMatch(q)) {
    answer = 'موقع المتجر: ${value('location')}';
  } else if (RegExp('دوام|ساعات|مفتوح').hasMatch(q)) {
    answer = 'أوقات الدوام: ${value('hours')}';
  } else if (RegExp('استرجاع|ارجاع|استبدال').hasMatch(q)) {
    answer = 'سياسة الاسترجاع: ${value('returnsPolicy')}';
  } else if (RegExp('رابط|تطبيق').hasMatch(q)) {
    answer = 'رابط التطبيق: ${value('appUrl')}';
  }
  if (product['name_ar'] != null) answer = '${product['name_ar']}: $answer';
  return {
    'answer': answer,
    'source': 'local_store_settings',
    'payment_confirmed': false,
    'reserved': false,
    'requires_explicit_checkout': true,
  };
}

List<String> localSmartReplies(Map<String, dynamic> settings, String text) => [
  '${localStoreAnswer(settings, text)['answer']}',
  RegExp('اشتي|وين|ابغى|ابي|شلون').hasMatch(text)
      ? 'تمام، أراجع لك التفاصيل وأرد عليك بالمعلومة المعتمدة.'
      : 'شكرًا لتواصلك. سأراجع التفاصيل وأوافيك بالمعلومة المعتمدة.',
  'تحب أحوّل المحادثة إلى خدمة العملاء؟',
];

const localKnowledgeKeys = <String>{
  'currency',
  'city',
  'shippingInside',
  'shippingOutside',
  'deliveryInside',
  'deliveryOutside',
  'paymentMethods',
  'location',
  'hours',
  'returnsPolicy',
  'appUrl',
};
void validateLocalKnowledge(Map<String, dynamic> values) {
  for (final entry in values.entries) {
    if (!localKnowledgeKeys.contains(entry.key)) {
      throw StateError('chat_knowledge_invalid');
    }
    final value = entry.value;
    if (entry.key == 'paymentMethods') {
      if (value is! List ||
          value.length > 20 ||
          value.any((v) => v is! String || v.length > 200)) {
        throw StateError('chat_knowledge_invalid');
      }
    } else if (value is! String || value.length > 1000) {
      throw StateError('chat_knowledge_invalid');
    }
  }
}
