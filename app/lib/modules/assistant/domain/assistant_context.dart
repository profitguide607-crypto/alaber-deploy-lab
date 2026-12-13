import 'assistant_contracts.dart';
import 'assistant_intent.dart';

enum AssistantScreen {
  store,
  product,
  cart,
  orders,
  payment,
  inventory,
  purchasing,
  reports,
  knowledge,
  backup,
  account,
  messaging,
  approvals,
  routing,
  collections,
  customers,
}

/// Closed screen categories only: query strings, document IDs and customer
/// names are never interpreted as authority, suggestions or executable URLs.
AssistantScreen assistantScreen(String path) {
  final route = Uri.tryParse(path)?.path ?? '/';
  if (route == '/admin/order-approvals') return AssistantScreen.approvals;
  if (route == '/admin/order-management' ||
      route.startsWith('/admin/delivery')) {
    return AssistantScreen.routing;
  }
  if (route == '/admin/collections' ||
      route == '/admin/settlements' ||
      route == '/admin/receipt-vouchers') {
    return AssistantScreen.collections;
  }
  if (route == '/admin/customers') return AssistantScreen.customers;
  if (route.startsWith('/product/')) return AssistantScreen.product;
  if (route == '/messages') return AssistantScreen.messaging;
  if (route == '/cart') return AssistantScreen.cart;
  if (route.startsWith('/admin/catalog') || route == '/catalog-editor') {
    return AssistantScreen.store;
  }
  if (route.startsWith('/admin/accounts')) return AssistantScreen.reports;
  if (route.startsWith('/admin/delivery')) return AssistantScreen.orders;
  if (route.contains('purchasing')) return AssistantScreen.purchasing;
  if (route.contains('inventory')) return AssistantScreen.inventory;
  if (route.contains('local-data')) return AssistantScreen.backup;
  if (route.contains('connect')) return AssistantScreen.knowledge;
  if (route.contains('report') ||
      route.contains('accounting') ||
      route.contains('journal')) {
    return AssistantScreen.reports;
  }
  if (route.contains('payment') || route.contains('banks')) {
    return AssistantScreen.payment;
  }
  if (route.contains('order') || route.contains('approval')) {
    return AssistantScreen.orders;
  }
  if (route == '/catalog' || route == '/categories' || route == '/') {
    return AssistantScreen.store;
  }
  return AssistantScreen.account;
}

String assistantScreenLabel(AssistantScreen screen) => switch (screen) {
  AssistantScreen.store => 'المتجر',
  AssistantScreen.product => 'تفاصيل المنتج',
  AssistantScreen.cart => 'السلة',
  AssistantScreen.orders => 'الطلبات',
  AssistantScreen.payment => 'المدفوعات',
  AssistantScreen.inventory => 'المخزون',
  AssistantScreen.purchasing => 'المشتريات',
  AssistantScreen.reports => 'التقارير',
  AssistantScreen.knowledge => 'معرفة المساعد',
  AssistantScreen.backup => 'النسخ والاستعادة',
  AssistantScreen.account => 'حسابي',
  AssistantScreen.messaging => 'المحادثات',
  AssistantScreen.approvals => 'مراجعة الطلبات والموافقات',
  AssistantScreen.routing => 'التعيين والتجهيز والشحن',
  AssistantScreen.collections => 'التحصيل المالي',
  AssistantScreen.customers => 'إدارة العملاء وتقاريرهم',
};

class AssistantPrompt {
  const AssistantPrompt(this.text, this.intent, [this.permission]);
  final String text;
  final AssistantIntent intent;
  final String? permission;
}

List<AssistantPrompt> assistantPrompts(
  AssistantScreen screen,
  AssistantScope scope, {
  AssistantPersona persona = AssistantPersona.customerService,
  Map<AssistantIntent, int> interests = const {},
}) {
  if (!scope.usable || scope.guest) return const [];
  const cart = AssistantPrompt(
    'كيف أراجع السلة قبل تأكيد الطلب؟',
    AssistantIntent.cart,
    'orders:read',
  );
  const orders = AssistantPrompt(
    'كيف أتتبع طلبي وأراجع حالة الدفع؟',
    AssistantIntent.orders,
    'orders:read',
  );
  const payment = AssistantPrompt(
    'ما طرق الدفع والحسابات المنشورة؟',
    AssistantIntent.payment,
  );
  const delivery = AssistantPrompt(
    'كيف يُحسب سعر التوصيل؟',
    AssistantIntent.delivery,
  );
  const product = AssistantPrompt(
    'كيف أبحث باسم الصنف أو رمزه؟',
    AssistantIntent.product,
    'catalog:read',
  );
  const offers = AssistantPrompt(
    'كيف أتحقق من العروض والسعر النهائي؟',
    AssistantIntent.offers,
    'catalog:read',
  );
  const statement = AssistantPrompt(
    'كيف أحصل على كشف حسابي؟',
    AssistantIntent.statement,
    'orders:read',
  );
  const backup = AssistantPrompt(
    'ما نطاق النسخ الاحتياطي والاستعادة؟',
    AssistantIntent.backup,
    'companies:manage',
  );
  const privacy = AssistantPrompt(
    'كيف تُحمى بياناتي وذاكرة المحادثة؟',
    AssistantIntent.privacy,
  );
  const support = AssistantPrompt(
    'كيف أتواصل مع الإدارة المختصة؟',
    AssistantIntent.handoff,
  );
  final rows = <AssistantPrompt>[
    if (persona == AssistantPersona.merchant) ...[
      const AssistantPrompt(
        'كيف أقرأ التقرير دون جمع عملات مختلفة؟',
        AssistantIntent.reports,
        'reports:read',
      ),
      const AssistantPrompt(
        'ما الفرق بين تعريف الصنف والمخزون؟',
        AssistantIntent.inventory,
        'inventory:read',
      ),
    ],
    ...switch (screen) {
      AssistantScreen.store ||
      AssistantScreen.product => [product, offers, delivery, payment],
      AssistantScreen.cart => [cart, payment, delivery, orders],
      AssistantScreen.approvals => [
        const AssistantPrompt(
          'ما الذي أراجعه قبل الموافقة على الطلب؟',
          AssistantIntent.approval,
          'screen:approvals',
        ),
        const AssistantPrompt(
          'كيف أختار المحصل والموصل قبل التجهيز والشحن؟',
          AssistantIntent.approval,
          'screen:order-management',
        ),
        support,
      ],
      AssistantScreen.routing => [
        const AssistantPrompt(
          'كيف أختار المحصل والموصل وحساب التحصيل؟',
          AssistantIntent.approval,
          'screen:order-management',
        ),
        const AssistantPrompt(
          'ما الخطوة بعد التجهيز والشحن وقبل تأكيد الاستلام؟',
          AssistantIntent.approval,
          'screen:order-management',
        ),
        delivery,
        support,
      ],
      AssistantScreen.collections => [
        const AssistantPrompt(
          'كيف أراجع الرصيد والسندات قبل التحصيل؟',
          AssistantIntent.payment,
          'payments:write',
        ),
        payment,
        support,
      ],
      AssistantScreen.customers => [
        const AssistantPrompt(
          'كيف أفتح تقارير العملاء والمديونية والتحصيل؟',
          AssistantIntent.reports,
          'accounting:read',
        ),
        const AssistantPrompt(
          'كيف أفعل عضوية عميل دون كلمة مرور افتراضية؟',
          AssistantIntent.approval,
          'users:manage',
        ),
        support,
      ],
      AssistantScreen.orders => [orders, statement, delivery, support],
      AssistantScreen.payment => [payment, statement, support, privacy],
      AssistantScreen.backup => [backup, privacy, support],
      AssistantScreen.inventory => [
        const AssistantPrompt(
          'ما الفرق بين تعريف الصنف والمخزون؟',
          AssistantIntent.inventory,
          'inventory:read',
        ),
        product,
        support,
      ],
      AssistantScreen.purchasing => [
        const AssistantPrompt(
          'ما الذي أراجعه قبل اعتماد المشتريات؟',
          AssistantIntent.purchasing,
          'purchasing:read',
        ),
        payment,
        support,
      ],
      AssistantScreen.reports => [
        const AssistantPrompt(
          'كيف أقرأ التقرير دون جمع عملات مختلفة؟',
          AssistantIntent.reports,
          'reports:read',
        ),
        statement,
        privacy,
      ],
      AssistantScreen.knowledge => [
        const AssistantPrompt(
          'كيف يتكيف المساعد مع البيانات الجديدة؟',
          AssistantIntent.knowledge,
          'companies:manage',
        ),
        privacy,
        product,
      ],
      AssistantScreen.messaging => [
        const AssistantPrompt(
          'كيف أراسل خدمة العملاء داخل التطبيق؟',
          AssistantIntent.handoff,
        ),
        const AssistantPrompt(
          'كيف أنضم إلى مجموعة خاصة؟',
          AssistantIntent.handoff,
        ),
        privacy,
        support,
      ],
      AssistantScreen.account => [statement, orders, privacy, support],
    },
    if (persona == AssistantPersona.sales) offers,
    if (persona == AssistantPersona.personal) statement,
    privacy,
    support,
  ];
  final unique = <String, AssistantPrompt>{};
  for (final row in rows) {
    if (row.permission == null || scope.permissions.contains(row.permission)) {
      unique.putIfAbsent(row.text, () => row);
    }
  }
  final result = unique.values.toList();
  // Stable tie-breaker: a preference cannot surface an unauthorized prompt.
  final order = {for (var i = 0; i < result.length; i++) result[i].text: i};
  result.sort((a, b) {
    final rank = (interests[b.intent] ?? 0).compareTo(interests[a.intent] ?? 0);
    return rank != 0 ? rank : order[a.text]!.compareTo(order[b.text]!);
  });
  return List.unmodifiable(result.take(4));
}

/// Opt-in, modal-local, monotonic expiry; stores categories, never question text,
/// customer data, secrets, embeddings or financial values. No disk or network.
class AssistantSessionPreferences {
  bool enabled = false;
  int last = 0;
  final Map<AssistantIntent, int> _counts = {};
  void consent(bool value) {
    clear();
    enabled = value;
  }

  void clear() {
    _counts.clear();
    last = 0;
  }

  void observe(AssistantIntent intent, int now) {
    if (!enabled) return;
    interests(now);
    _counts[intent] = ((_counts[intent] ?? 0) + 1).clamp(0, 20);
    last = now;
  }

  Map<AssistantIntent, int> interests(int now) {
    if (!enabled || now - last >= 15 * 60000 || now < last) clear();
    return Map.unmodifiable(_counts);
  }
}
