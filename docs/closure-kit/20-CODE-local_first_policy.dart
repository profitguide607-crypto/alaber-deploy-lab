// ALABER · PH-2 · T-2-01
// local_first_policy.dart — سياسة Local-First القابلة للاختبار
// يُغلق GAP-5: التصنيف يصبح في الكود لا في وثيقة.
//
// الحالة: جاهز للتطبيق · غير مُختبَر في هذه الجلسة (لا SDK) → يُصنَّف CODED حتى EV-2-01.
// المسار المقترح: app/lib/core/local_first/engine/local_first_policy.dart

/// قدرة المسار على العمل بلا شبكة.
enum OfflineCapability {
  /// يجب أن تعمل بالكامل دون اتصال: قراءة من التخزين المحلي وكتابة عبر outbox.
  offlineCapable,

  /// بطبيعتها تحتاج الخادم: تُظهر حالة صريحة للمستخدم، ولا تدّعي العمل بلا شبكة.
  explicitlyOnline,

  /// ليست وظيفة أعمال (تحميل، إعدادات جهاز، إدارة بيانات محلية).
  infrastructure,
}

/// وصف مسار واحد مع مسوّغه — المسوّغ إلزامي حتى لا يصبح التصنيف اعتباطياً.
class RouteCapability {
  const RouteCapability(this.capability, this.rationale, this.phase);
  final OfflineCapability capability;
  final String rationale;
  final String phase;
}

class LocalFirstPolicy {
  const LocalFirstPolicy._();

  /// إصدار السياسة — يُرفع عند أي تغيير في التصنيف، ويُسجَّل في ADR.
  static const String policyVersion = '1.0.0';

  static const Map<String, RouteCapability> _routes = {
    // ── 19 مسار أعمال يعمل بلا شبكة ─────────────────────────────
    '/catalog': RouteCapability(OfflineCapability.offlineCapable,
        'قراءة من cache محلي: أصناف وأسعار محفوظة + بحث محلي', 'PH-2'),
    '/categories': RouteCapability(OfflineCapability.offlineCapable,
        'بيانات مرجعية شبه ثابتة', 'PH-2'),
    '/product/:slug': RouteCapability(OfflineCapability.offlineCapable,
        'تفاصيل صنف وتوفّر من cache الكتالوج', 'PH-2'),
    '/cart': RouteCapability(OfflineCapability.offlineCapable,
        'السلة أصلها الجهاز: إضافة/حذف/حساب محلي', 'PH-2'),
    '/orders': RouteCapability(OfflineCapability.offlineCapable,
        'الطلبات تُنشأ محلياً وتُزامَن عبر outbox', 'PH-2'),
    '/orders/:orderId': RouteCapability(OfflineCapability.offlineCapable,
        'تفاصيل من السجل المحلي + حالة مزامنة', 'PH-2'),
    '/notifications': RouteCapability(OfflineCapability.offlineCapable,
        'تُقرأ من lf_notifications وتُحدَّث عند الاتصال', 'PH-2'),
    '/admin/catalog': RouteCapability(OfflineCapability.offlineCapable,
        'إدارة أصناف وأسعار مع outbox', 'PH-2'),
    '/admin/customers': RouteCapability(OfflineCapability.offlineCapable,
        'عملاء وتحصيل؛ كشف حساب محفوظ', 'PH-2'),
    '/admin/collections': RouteCapability(OfflineCapability.offlineCapable,
        'تحصيل نقدي في المتجر يُسجَّل محلياً', 'PH-2'),
    '/admin/inventory': RouteCapability(OfflineCapability.offlineCapable,
        'جرد وتسوية على أرض الواقع + حركة مخزون', 'PH-2'),
    '/admin/manual-sales': RouteCapability(OfflineCapability.offlineCapable,
        'بيع يدوي (POS): فاتورة + قيد + طباعة محلية', 'PH-2'),
    '/admin/tax-policy': RouteCapability(OfflineCapability.offlineCapable,
        'قراءة النسخة الضريبية الفعّالة محلياً', 'PH-2'),
    '/admin/purchasing': RouteCapability(OfflineCapability.offlineCapable,
        'أوامر شراء تُنشأ عند المورد ثم تُزامَن', 'PH-3'),
    '/admin/purchasing/invoice/:orderId': RouteCapability(OfflineCapability.offlineCapable,
        'عرض وطباعة من بيانات محلية', 'PH-3'),
    '/admin/accounts': RouteCapability(OfflineCapability.offlineCapable,
        'دليل الحسابات مرجعي: عرض وإنشاء', 'PH-3'),
    '/admin/cost-centers': RouteCapability(OfflineCapability.offlineCapable,
        'مراكز تكلفة مرجعية', 'PH-3'),
    '/admin/banks': RouteCapability(OfflineCapability.offlineCapable,
        'إعداد حسابات بنكية وربط محاسبي', 'PH-3'),
    '/admin/currencies': RouteCapability(OfflineCapability.offlineCapable,
        'أسعار صرف محفوظة وتثبيت سعر تشغيلي', 'PH-3'),

    // ── 3 مسارات أعمال تحتاج اتصالاً بطبيعتها ────────────────────
    '/admin/reports': RouteCapability(OfflineCapability.explicitlyOnline,
        'التقارير المالية تحتاج مصدر الحقيقة الكامل؛ عرض cache فقط مضلّل', 'PH-4'),
    '/admin/marketplace': RouteCapability(OfflineCapability.explicitlyOnline,
        'عروض من مصادر خارجية بطبيعتها', 'PH-6'),
    '/admin/connect': RouteCapability(OfflineCapability.explicitlyOnline,
        'محادثة/مساعد خارجي مع قرار fail-closed', 'PH-6'),

    // ── 10 مسارات بنية تحتية / حساب ──────────────────────────────
    '/': RouteCapability(OfflineCapability.explicitlyOnline,
        'توجيه أولي يعتمد على جلسة الخادم', 'PH-0'),
    '/sign-in': RouteCapability(OfflineCapability.explicitlyOnline,
        'المصادقة تحتاج الخادم بالتصميم', 'PH-0'),
    '/change-password': RouteCapability(OfflineCapability.explicitlyOnline,
        'عملية حساسة على الخادم', 'PH-5'),
    '/account/sessions': RouteCapability(OfflineCapability.explicitlyOnline,
        'قائمة جلسات الخادم', 'PH-5'),
    '/admin/users': RouteCapability(OfflineCapability.explicitlyOnline,
        'إدارة مستخدمين تحتاج الخادم', 'PH-5'),
    '/account': RouteCapability(OfflineCapability.offlineCapable,
        'يعرض بيانات الجلسة المحفوظة', 'PH-2'),
    '/account/permissions': RouteCapability(OfflineCapability.offlineCapable,
        'الصلاحيات مخزّنة محلياً للفحص fail-closed', 'PH-2'),
    '/admin/companies': RouteCapability(OfflineCapability.offlineCapable,
        'مساحات العمل المحلية', 'PH-2'),
    '/admin/company-profile': RouteCapability(OfflineCapability.offlineCapable,
        'بيانات الشركة محفوظة محلياً', 'PH-2'),
    '/loading': RouteCapability(OfflineCapability.infrastructure,
        'حالة تحميل لا وظيفة', 'PH-0'),
    '/account/network-settings': RouteCapability(OfflineCapability.infrastructure,
        'إعداد شبكة محلي بحت', 'PH-0'),
    '/admin/local-data': RouteCapability(OfflineCapability.infrastructure,
        'إدارة البيانات المحلية نفسها', 'PH-2'),
  };

  /// يرمي استثناءً صريحاً بدل إرجاع قيمة صامتة — الانحراف يجب أن يفشل loudly.
  static RouteCapability require(String route) {
    final normalized = _normalize(route);
    final found = _routes[normalized];
    if (found == null) {
      throw StateError(
        'Unclassified route: "$route". '
        'أضف تصنيفاً في local_first_policy.dart قبل إتاحة المسار.',
      );
    }
    return found;
  }

  static bool isOfflineCapable(String route) =>
      require(route).capability == OfflineCapability.offlineCapable;

  static Set<String> get classifiedRoutes => _routes.keys.toSet();

  static int get offlineCapableCount => _routes.values
      .where((r) => r.capability == OfflineCapability.offlineCapable)
      .length;

  static int get explicitlyOnlineCount => _routes.values
      .where((r) => r.capability == OfflineCapability.explicitlyOnline)
      .length;

  /// يحوّل مساراً فعلياً (`/product/abc`) إلى نمطه (`/product/:slug`).
  static String _normalize(String route) {
    if (_routes.containsKey(route)) return route;
    final segments = route.split('/').where((s) => s.isNotEmpty).toList();
    for (var take = segments.length; take >= 1; take--) {
      final prefix = '/${segments.take(take).join('/')}';
      if (_routes.containsKey(prefix)) return prefix;
      final wildcard = '/${[
        ...segments.take(take - 1),
        ':id',
      ].join('/')}';
      if (_routes.containsKey(wildcard)) return wildcard;
    }
    return route;
  }

  /// نص الحالة للمسارات التي تحتاج اتصالاً — لا «خطأ شبكة» عام.
  static String? onlineNoticeFor(String route) {
    final capability = require(route).capability;
    if (capability != OfflineCapability.explicitlyOnline) return null;
    final normalized = _normalize(route);
    switch (normalized) {
      case '/admin/reports':
        return 'التقارير المالية تحتاج اتصالاً.';
      case '/admin/marketplace':
        return 'تصفّح السوق يحتاج اتصالاً.';
      case '/admin/connect':
        return 'المحادثة والمساعد يحتاجان اتصالاً.';
      case '/sign-in':
        return 'تسجيل الدخول يحتاج اتصالاً.';
      default:
        return 'هذه الشاشة تحتاج اتصالاً.';
    }
  }
}
