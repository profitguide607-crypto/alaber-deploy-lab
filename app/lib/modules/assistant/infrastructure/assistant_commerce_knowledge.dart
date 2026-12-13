import '../../../core/database/local_entity_store.dart';
import '../../../features/shipping/delivery_categories.dart';
import '../../../features/payments/local_payment_service.dart';
import '../domain/assistant_contracts.dart';
import '../domain/assistant_intent.dart';

/// Reads through existing customer-facing payment and cart contracts.
class AssistantCommerceKnowledge {
  const AssistantCommerceKnowledge(this.store, this.scope, this.current);
  final LocalEntityStore store;
  final AssistantScope scope;
  final AssistantScopeGuard current;

  Future<List<AssistantRecord>> read(
    AssistantIntent intent, {
    required LocalPaymentService payments,
  }) async {
    if (!current(scope)) return const [];
    final rows = <AssistantRecord>[];
    final accountScope =
        'account=${scope.user};company=${scope.company};warehouse=${scope.warehouse ?? ''}';
    void guide(String id, String title, String text) => rows.add(
      AssistantRecord(
        id: id,
        company: scope.company,
        kind: AssistantRecordKind.guide,
        approved: true,
        title: title,
        text: text,
      ),
    );
    switch (intent) {
      case AssistantIntent.cart:
        guide(
          'guide:cart-v1',
          'شرح السلة وتأكيد الطلب',
          'السلة مسودة وليست فاتورة معتمدة. راجع الشركة والمستودع والصنف والكمية والسعر، ثم عنوان المستلم وفئة التوصيل وطريقة الدفع. التأكيد النهائي يتم من شاشة السلة بعد مراجعتك، وليس من نص المحادثة. قد تختلف الرسوم النهائية حسب الفئة والضرائب المطبقة.',
        );
        if (scope.permissions.contains('orders:read') &&
            scope.warehouse != null) {
          final lines = store.listScoped('cart_line', accountScope);
          if (!current(scope)) return const [];
          final mine = lines
              .where(
                (r) =>
                    r['company_id'] == scope.company &&
                    r['warehouse_id'] == scope.warehouse,
              )
              .toList();
          rows.add(
            AssistantRecord(
              id: 'personal:cart',
              company: scope.company,
              user: scope.user,
              warehouse: scope.warehouse,
              kind: AssistantRecordKind.personal,
              approved: true,
              title: 'سلتك الحالية',
              text:
                  'عدد أصناف السلة في المستودع المختار: ${mine.length}. افتح السلة لمراجعة إجماليها المعتمد دون جمع عملات مختلفة.',
            ),
          );
        }
        break;
      case AssistantIntent.orders:
        guide(
          'guide:orders-v1',
          'الطلبات والاستلام والمرتجعات',
          'افتح طلباتي لعرض طلبات حسابك في الشركة والمستودع المختارين. الموافقة ثم التجهيز والشحن والاستلام حالات مختلفة. تأكيد الاستلام ليس سند تحصيل؛ الدفع المثبت من السندات المعتمدة. المرتجع يحتاج مساره ومراجعته ولا يصرف المساعد مبلغًا.',
        );
        if (scope.permissions.contains('orders:read') &&
            scope.warehouse != null) {
          final orders = store.listScoped('order', accountScope);
          if (!current(scope)) return const [];
          for (final order
              in orders
                  .where(
                    (r) =>
                        r['company_id'] == scope.company &&
                        r['warehouse_id'] == scope.warehouse &&
                        r['owner_account_id'] == scope.user,
                  )
                  .take(3)) {
            rows.add(
              AssistantRecord(
                id: 'personal:order:${order['id']}',
                company: scope.company,
                user: scope.user,
                warehouse: scope.warehouse,
                kind: AssistantRecordKind.personal,
                approved: true,
                title: 'طلبك ${order['order_number'] ?? ''}',
                text:
                    'حالة الطلب: ${order['status'] ?? 'غير موثقة'}. حالة الدفع: ${order['payment_status'] ?? 'غير موثقة'}. افتح الطلب للمصدر والتأكيدات.',
              ),
            );
          }
        }
        break;
      case AssistantIntent.payment:
        guide(
          'guide:payment-v1',
          'الدفع والتحويل والحسابات',
          'طرق التحويل المعروضة من إعدادات الشركة المنشورة فقط. مرجع التحويل أو رفع صورة إثبات ليس تأكيد وصول مبلغ؛ تراجع المالية الإثبات. لا تشارك الرقم السري أو رمز OTP أو بيانات البطاقة مع المساعد. لا يحوّل المساعد أموالًا.',
        );
        final methods = await payments.methods(scope.company);
        if (!current(scope)) return const [];
        for (final method in methods.take(5)) {
          guide(
            'payment:${method['id']}',
            '${method['public_label'] ?? 'طريقة دفع منشورة'}',
            '${method['destination_name'] ?? ''}\nالعملة: ${method['currency'] ?? 'راجع الطريقة'}\n'
                '${(method['public_account'] as String? ?? '').isEmpty ? 'رقم الحساب غير منشور للعملاء.' : 'الحساب المنشور: ${method['public_account']}'}\n'
                '${method['account_holder'] ?? ''}\n${method['public_instructions'] ?? ''}',
          );
        }
        break;
      case AssistantIntent.delivery:
        guide(
          'guide:delivery-v1',
          'سعر التوصيل ونطاق الخدمة',
          'سعر التوصيل من الفئات المعتمدة لإدارة الشحن، وليس تخمين المسافة. صلاحية الفئة للعنوان والرسوم النهائية تُراجع في السلة. رسوم العميل ليست عمولة شركة التوصيل، ولا يعد تأكيد التسليم تحصيلًا نقديًا.',
        );
        for (final category in DeliveryCategories.list(
          store,
          scope.company,
          onlyActive: true,
        ).take(5)) {
          guide(
            'delivery:${category.id}',
            category.nameAr,
            'رسم الفئة المسجل: ${category.formatFee()}. سياسة النطاق: ${category.serviceAreaPolicy}. '
                '${category.serviceAreas.isEmpty ? 'راجع انطباق العنوان في السلة.' : 'المناطق المسجلة: ${category.serviceAreas.join('، ')}'}',
          );
        }
        break;
      case AssistantIntent.approval:
        guide(
          'guide:approval-v1',
          'الموافقات تحتاج مراجعة مخوّلة',
          'لن أعتمد طلبًا أو دفعة من المحادثة. صاحب الصلاحية يفتح شاشة الموافقات ويراجع المستند ثم يؤكد صراحةً. تغيير شخصية المساعد لا يمنح صلاحية موافقة. للحالات غير المخولة راجع إدارة الموافقات.',
        );
        break;
      case AssistantIntent.offers:
        guide(
          'guide:offers-v1',
          'العروض والخصومات',
          'العروض من الصنف المنشور وسياسة التخفيض الفعلية في المتجر. لا أختلق قسيمة أو مدة صلاحية أو سعرًا مخفضًا. افتح بطاقة الصنف والسلة لعرض السعر النهائي المعتمد؛ وجود وصف تسويقي لا يثبت سريان عرض.',
        );
        break;
      case AssistantIntent.handoff:
        guide(
          'guide:handoff-v1',
          'التوجيه إلى الإدارة المختصة',
          'المنتجات والعروض: المبيعات. الطلبات والمرتجعات: خدمة العملاء. التحويلات وكشف الحساب: المالية والتحصيل. النطاق والرسوم: الشحن والتوصيل. للتواصل دون واتساب اضغط مراسلة خدمة العملاء داخل التطبيق واختر جهة منشورة بالاسم أو الرقم. لن يُرسل سجل المساعد أو كشف حساب تلقائيًا. المجموعة بدعوة تقبلها أولًا ولا تعرض رسائل ما قبل الانضمام. في الوضع المحلي تبقى الرسائل على هذا الجهاز؛ مراسلة الأجهزة الأخرى تحتاج خدمة الشركة المتصلة. لا تُرسل كلمات المرور أو رموز التحقق.',
        );
        break;
      default:
        break;
    }
    return current(scope) ? rows : const [];
  }
}
