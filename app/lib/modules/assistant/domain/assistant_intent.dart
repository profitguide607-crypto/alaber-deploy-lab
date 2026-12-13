import 'assistant_settings.dart';

enum AssistantPersona { sales, customerService, personal, merchant }

enum AssistantIntent {
  product,
  cart,
  orders,
  payment,
  delivery,
  statement,
  approval,
  offers,
  handoff,
  inventory,
  purchasing,
  reports,
  knowledge,
  privacy,
  backup,
  general,
}

AssistantIntent assistantIntent(String query) {
  final text = normalizeAssistantSearch(query);
  bool has(String pattern) => RegExp(pattern, unicode: true).hasMatch(text);
  if (has(
    r'مندوب|خدم[ةه] العملاء|مراسل|دردش|مجموع[ةه] خاص|انضم|كلمني|حو[ّ]?لني|customer service|live agent',
  )) {
    return AssistantIntent.handoff;
  }
  if (has(
    r'خصوصي|حمايه|حماية|تفضيلات|ذاكره|ذاكرة|بياناتي|privacy|memory|preferences',
  )) {
    return AssistantIntent.privacy;
  }
  if (has(r'نسخ احتياط|نسخه احتياط|النسخ|النسخة|استعاد|backup|restore')) {
    return AssistantIntent.backup;
  }
  if (has(r'كشف\s*حساب|رصيدي|حسابي المالي|statement|my balance')) {
    return AssistantIntent.statement;
  }
  if (has(
    r'معرفه|معرفة|يتكيف|يتعلم|تدريب|بيانات جديد|البيانات الجديد|knowledge|learning|new data',
  )) {
    return AssistantIntent.knowledge;
  }
  if (has(r'مشتريات|المشتريات|توريد|مورد|purchase|supplier')) {
    return AssistantIntent.purchasing;
  }
  if (has(r'مخزون|المخزون|جرد|مستودعات|inventory|stock|warehouse')) {
    return AssistantIntent.inventory;
  }
  if (has(
    r'تقرير|التقرير|تقارير|التقارير|ارباح|ميزاني|report|profit|analytics',
  )) {
    return AssistantIntent.reports;
  }
  if (has(r'سله|سلة|cart|checkout|انهاء الشراء')) return AssistantIntent.cart;
  if (has(r'موافق|اعتماد|approve')) return AssistantIntent.approval;
  if (has(r'طلباتي|طلبي|طلب\s*رقم|تتبع|order|استلام|مرتجع|ارجاع')) {
    return AssistantIntent.orders;
  }
  if (has(r'دفع|سداد|تحويل|حوال|حسابات|محفظ|بنك|بطاق|payment|bank|wallet')) {
    return AssistantIntent.payment;
  }
  if (has(r'توصيل|شحن|تسليم|delivery|shipping')) {
    return AssistantIntent.delivery;
  }
  if (has(r'عروض|عرض خاص|خصم|تخفيض|offer|discount')) {
    return AssistantIntent.offers;
  }
  if (has(r'مسؤول|ادار|مدير|موظف|شكوى|شكاوي|دعم|تواصل|support|human|contact')) {
    return AssistantIntent.handoff;
  }
  if (has(r'سعر|صنف|منتج|متوفر|عندكم|عندك|اريد|ابغ|اشتري|product|sku|price')) {
    return AssistantIntent.product;
  }
  return AssistantIntent.general;
}

String assistantDepartment(AssistantIntent intent) => switch (intent) {
  AssistantIntent.payment ||
  AssistantIntent.statement ||
  AssistantIntent.reports => 'المالية والتحصيل',
  AssistantIntent.delivery => 'الشحن والتوصيل',
  AssistantIntent.product || AssistantIntent.offers => 'المبيعات',
  AssistantIntent.inventory || AssistantIntent.purchasing => 'التوريد والمخزون',
  AssistantIntent.approval => 'إدارة الموافقات',
  _ => 'خدمة العملاء',
};
String assistantPersonaLabel(AssistantPersona persona) => switch (persona) {
  AssistantPersona.sales => 'مساعد المبيعات',
  AssistantPersona.customerService => 'خدمة العملاء',
  AssistantPersona.personal => 'مساعدك الشخصي',
  AssistantPersona.merchant => 'مساعد التاجر',
};

/// A persona or inferred intent is presentation, never authorization.
String? assistantActionRoute(AssistantIntent intent, Set<String> permissions) {
  bool allow(String value) => permissions.contains(value);
  return switch (intent) {
    AssistantIntent.cart when allow('orders:read') && allow('screen:cart') =>
      '/cart',
    AssistantIntent.orders
        when allow('orders:read') && allow('screen:orders') =>
      '/orders',
    AssistantIntent.product ||
    AssistantIntent.offers when allow('catalog:read') => '/catalog',
    AssistantIntent.approval
        when allow('orders:write') && allow('screen:approvals') =>
      '/admin/order-approvals',
    _ => null,
  };
}
