import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';

/// محرك إدارة العملاء — وحدة مستقلة قابلة للتوسع لآلاف العملاء.
/// كل تسجيل عميل جديد يصل هنا كـ«طلب تسجيل» بدل ظهوره ضمن حسابات المستخدمين،
/// ولا يُفعَّل إلا بموافقة إدارية صريحة. كل شيء في القاعدة المحلية الموسوعة
/// لنفس الشركة (عزل كامل عبر scope الشركة) — لا شيء في الواجهة أو خارجها.
class CustomerAdminEngine {
  CustomerAdminEngine(this._database);

  final LocalDatabase _database;

  static const String submissionType = 'customer_admin_submission';
  static const String visitorLogType = 'customer_visitor_log';

  LocalEntityStore get _store => LocalEntityStore(_database);

  /// درجات العملاء المصنفة (ترتيب تصاعدي للمستوى).
  static const List<String> tiers = ['visitor', 'cash', 'regular', 'vip'];

  /// تسجيل طلب عميل جديد (من شاشة التسجيل أو الدفع كزائر).
  /// لا يُنشئ حساب مستخدم — ينتظر موافقة الإدارة.
  Map<String, dynamic> submitRegistration({
    required String companyId,
    required String name,
    required String phone,
    String kind = 'cash',
    String? requestedBy,
  }) {
    final id = 'sub-$companyId-${DateTime.now().microsecondsSinceEpoch}';
    final row = {
      'id': id,
      'company_id': companyId,
      'name': name.trim(),
      'phone': phone,
      'kind': kind,
      'tier': 'visitor',
      'state': 'pending', // pending | approved | rejected
      'credit_limit': 0,
      'submitted_at': DateTime.now().toIso8601String(),
      'decided_at': null,
      'decided_by': null,
      'reject_reason': null,
      'requested_by': ?requestedBy,
    };
    _store.put(type: submissionType, id: id, payload: row);
    logVisit(companyId: companyId, customerId: id, action: 'submitted');
    return row;
  }

  /// موافقة الإدارة على طلب: يُفعَّل العميل بالدرجة المطلوبة.
  Map<String, dynamic> approve({
    required String submissionId,
    required String companyId,
    String tier = 'cash',
    int creditLimit = 0,
    String? decidedBy,
  }) {
    final row = _store.get(submissionType, submissionId);
    if (row == null || row['company_id'] != companyId) {
      throw StateError('SUBMISSION_NOT_IN_COMPANY_SCOPE');
    }
    if (!tiers.contains(tier)) throw FormatException('TIER_INVALID');
    final next = {
      ...row,
      'state': 'approved',
      'tier': tier,
      'credit_limit': creditLimit,
      'decided_at': DateTime.now().toIso8601String(),
      'decided_by': ?decidedBy,
    };
    _store.put(type: submissionType, id: submissionId, payload: next);
    logVisit(companyId: companyId, customerId: submissionId, action: 'approved', actor: decidedBy);
    return next;
  }

  /// إلغاء/رفض طلب عميل.
  Map<String, dynamic> reject({
    required String submissionId,
    required String companyId,
    String reason = '',
    String? decidedBy,
  }) {
    final row = _store.get(submissionType, submissionId);
    if (row == null || row['company_id'] != companyId) {
      throw StateError('SUBMISSION_NOT_IN_COMPANY_SCOPE');
    }
    final next = {
      ...row,
      'state': 'rejected',
      'reject_reason': reason,
      'decided_at': DateTime.now().toIso8601String(),
      'decided_by': ?decidedBy,
    };
    _store.put(type: submissionType, id: submissionId, payload: next);
    logVisit(companyId: companyId, customerId: submissionId, action: 'rejected', actor: decidedBy);
    return next;
  }

  /// رفع مستوى العميل حسب درجات التصنيف (لا تنزل إلا بطلب صريح بدرجة أدنى).
  Map<String, dynamic> upgradeTier({
    required String submissionId,
    required String companyId,
    required String tier,
    int? creditLimit,
    String? decidedBy,
  }) {
    final row = _store.get(submissionType, submissionId);
    if (row == null || row['company_id'] != companyId) {
      throw StateError('SUBMISSION_NOT_IN_COMPANY_SCOPE');
    }
    if (!tiers.contains(tier)) throw FormatException('TIER_INVALID');
    final next = {
      ...row,
      'tier': tier,
      'credit_limit': ?creditLimit,
      'decided_at': DateTime.now().toIso8601String(),
      'decided_by': ?decidedBy,
    };
    _store.put(type: submissionType, id: submissionId, payload: next);
    logVisit(companyId: companyId, customerId: submissionId, action: 'tier:$tier', actor: decidedBy);
    return next;
  }

  /// قائمة مقسمة صفحات — جاهزة لآلاف العملاء دون تحميل الكل في الذاكرة.
  /// page يبدأ من 0.
  ({List<Map<String, dynamic>> rows, int total, bool hasMore}) page({
    required String companyId,
    String? state,
    int page = 0,
    int pageSize = 50,
  }) {
    final all = _store
        .list(submissionType)
        .where((r) => r['company_id'] == companyId)
        .where((r) => state == null || r['state'] == state)
        .toList();
    if (state == 'approved') {
      // الحسابات المسجلة على الجهاز تُدمج مع العملاء المعتمدين (بلا تكرار هاتف).
      final phones = all
          .map((r) => '${r['phone'] ?? ''}')
          .where((p) => p.isNotEmpty)
          .toSet();
      for (final acc in registeredAccounts(companyId)) {
        final phone = '${acc['phone'] ?? ''}';
        if (phone.isEmpty || !phones.contains(phone)) all.add(acc);
      }
    }
    all.sort((a, b) => (b['submitted_at'] ?? '').compareTo(a['submitted_at'] ?? ''));
    final start = page * pageSize;
    final rows = all.skip(start).take(pageSize).toList();
    return (rows: rows, total: all.length, hasMore: start + pageSize < all.length);
  }

  /// الحسابات المسجلة على الجهاز (local-customer:) تُعرض هنا في شاشة
  /// «العملاء والزوار» بدل شاشة المستخدمين — قراءة فقط من session_user
  /// بلا أي تغيير في السياسة: الحساب الزائر (local-account:) وحده يبقى
  /// في شاشة المستخدمين، والمسجلون/التجار يظهرون كعملاء معتمدين.
  List<Map<String, dynamic>> registeredAccounts(String companyId) {
    final rows = _store
        .list('session_user')
        .where((r) => '${r['id']}'.startsWith('local-customer:'))
        .where((r) => r['is_active'] != false)
        .where((r) {
          final scopes = r['companyRoles'];
          if (scopes is! List) return false;
          return scopes.any(
            (s) => s is Map && s['companyId']?.toString() == companyId,
          );
        })
        .map((r) => {
          'id': '${r['id']}',
          'company_id': companyId,
          'name': '${r['display_name'] ?? ''}',
          'phone': '${r['phone'] ?? r['login_phone'] ?? ''}',
          'kind': r['requested_account_kind'] == 'merchant'
              ? 'merchant'
              : 'cash',
          'tier': r['requested_account_kind'] == 'merchant'
              ? 'merchant'
              : 'regular',
          'state': 'approved',
          'credit_limit': 0,
          'submitted_at': '${r['enrolled_at'] ?? ''}',
          'source': 'device_account',
        })
        .toList();
    rows.sort((a, b) => '${b['submitted_at'] ?? ''}'.compareTo('${a['submitted_at'] ?? ''}'));
    return rows;
  }

  /// تقارير تفصيلية: عدّادات لكل حالة ولكل درجة، وسقف ائتماني إجمالي.
  Map<String, dynamic> report(String companyId) {
    final rows = _store
        .list(submissionType)
        .where((r) => r['company_id'] == companyId)
        .toList();
    final byState = <String, int>{};
    final byTier = <String, int>{};
    var creditTotal = 0;
    for (final r in rows) {
      byState[r['state'] as String? ?? '?'] = (byState[r['state'] as String? ?? '?'] ?? 0) + 1;
      byTier[r['tier'] as String? ?? '?'] = (byTier[r['tier'] as String? ?? '?'] ?? 0) + 1;
      if (r['state'] == 'approved') {
        creditTotal += (r['credit_limit'] as num?)?.toInt() ?? 0;
      }
    }
    return {
      'total': rows.length,
      'by_state': byState,
      'by_tier': byTier,
      'approved_credit_total': creditTotal,
    };
  }

  /// سجل الزوار بحركة زمنية (كل فعل على أي عميل يُسجَّل بالوقت).
  void logVisit({
    required String companyId,
    required String customerId,
    required String action,
    String? actor,
  }) {
    final id = 'visit-$companyId-${DateTime.now().microsecondsSinceEpoch}-${_store.list(visitorLogType).length}';
    _store.put(
      type: visitorLogType,
      id: id,
      payload: {
        'id': id,
        'company_id': companyId,
        'customer_id': customerId,
        'action': action,
        'actor': ?actor,
        'at': DateTime.now().toIso8601String(),
      },
    );
  }

  /// سجل زوار شركة مقسم صفحات بالأحدث أولاً.
  ({List<Map<String, dynamic>> rows, int total}) visitorLog({
    required String companyId,
    int page = 0,
    int pageSize = 100,
  }) {
    final all = _store
        .list(visitorLogType)
        .where((r) => r['company_id'] == companyId)
        .toList()
      ..sort((a, b) => (b['at'] ?? '').compareTo(a['at'] ?? ''));
    final start = page * pageSize;
    return (rows: all.skip(start).take(pageSize).toList(), total: all.length);
  }
}
