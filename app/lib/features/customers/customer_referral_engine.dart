import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import 'customer_admin_engine.dart';

/// محرك الإحالة والدعوات — يربط دليل الهاتف بمحرك العملاء:
/// دعوة عميل لعملاء آخرين (من دفتر الهاتف أو بإدخال يدوي) →
/// يُسجَّل المدعو كزائر (visitor) بطلب انضمام pending في محرك العملاء →
/// عند الموافقة يصبح مؤهلاً لفتح حساب.
/// العمولات: مخطط جاهز (referral_commission) خلف علم تطوير
/// [referralsEnabled] — لا تُحتسب ولا تُدفع إلا عند تفعيل الميزة.
class CustomerReferralEngine {
  CustomerReferralEngine(this._database, {this.referralsEnabled = false});

  final LocalDatabase _database;
  final bool referralsEnabled;

  static const String inviteType = 'customer_referral_invite';
  static const String commissionType = 'referral_commission';

  LocalEntityStore get _store => LocalEntityStore(_database);

  /// تطبيع رقم الهاتف — نفس قواعد محرك العملاء (يزيل 967/0 البادئة).
  static String normalizePhone(String raw) {
    var p = raw.replaceAll(RegExp(r'[^\d+]'), '');
    if (p.startsWith('+')) {
      p = p.substring(1);
    }
    if (p.startsWith('967') && p.length > 9) {
      p = p.substring(3);
    }
    if (p.startsWith('0') && p.length > 9) {
      p = p.substring(1);
    }
    return p;
  }

  static bool isValidPhone(String normalized) =>
      RegExp(r'^\d{9,10}$').hasMatch(normalized);

  /// دعوة من عميل قائم (referrer) لجهة من دليل الهاتف.
  /// المدعو يدخل كزائر بطلب انضمام — يوازي submitRegistration في المحرك.
  Map<String, dynamic> invite({
    required String companyId,
    required String referrerCustomerId,
    required String referrerName,
    required String inviteeName,
    required String inviteePhone,
    String? note,
  }) {
    final phone = normalizePhone(inviteePhone);
    if (!isValidPhone(phone)) throw StateError('PHONE_INVALID');
    if (inviteeName.trim().isEmpty) throw StateError('NAME_REQUIRED');
    if (!referralsEnabled) throw StateError('REFERRALS_DISABLED');
    // منع التكرار: نفس الهاتف في نفس الشركة لا يُدعى مرتين.
    final dup = _store
        .list(inviteType)
        .where((r) => r['company_id'] == companyId && r['invitee_phone'] == phone)
        .toList();
    if (dup.isNotEmpty) throw StateError('PHONE_ALREADY_INVITED');
    final id = 'inv-$companyId-${DateTime.now().microsecondsSinceEpoch}';
    final row = {
      'id': id,
      'company_id': companyId,
      'referrer_id': referrerCustomerId,
      'referrer_name': referrerName.trim(),
      'invitee_name': inviteeName.trim(),
      'invitee_phone': phone,
      'note': note?.trim() ?? '',
      'state': 'invited', // invited | joined | rejected
      'submission_id': null, // يُملأ عند تسجيل طلب الانضمام
      'created_at': DateTime.now().toIso8601String(),
    };
    _store.put(type: inviteType, id: id, payload: row);
    return row;
  }

  /// استيراد جهات من دليل الهاتف (مررة كأزواج اسم/هاتف من المنصة).
  /// كل جهة صالحة غير مدعوة سابقاً تُنشأ لها دعوة.
  ({int invited, int skipped}) inviteFromContacts({
    required String companyId,
    required String referrerCustomerId,
    required String referrerName,
    required List<({String name, String phone})> contacts,
  }) {
    var invited = 0, skipped = 0;
    for (final c in contacts) {
      try {
        invite(
          companyId: companyId,
          referrerCustomerId: referrerCustomerId,
          referrerName: referrerName,
          inviteeName: c.name,
          inviteePhone: c.phone,
        );
        invited++;
      } on StateError {
        skipped++;
      }
    }
    return (invited: invited, skipped: skipped);
  }

  /// تسجيل انضمام المدعو: ينشئ طلب تسجيل في محرك العملاء (زائر → pending)
  /// ويصل الدعوة بحالة joined. الموافقة اللاحقة عبر المحرك تجعله مؤهلاً
  /// لفتح حساب.
  Map<String, dynamic> acceptJoin({
    required String inviteId,
    required String companyId,
  }) {
    final inv = _store.get(inviteType, inviteId);
    if (inv == null || inv['company_id'] != companyId) {
      throw StateError('INVITE_NOT_FOUND');
    }
    if (inv['state'] != 'invited') throw StateError('INVITE_STATE_INVALID');
    final engine = CustomerAdminEngine(_database);
    final submission = engine.submitRegistration(
      companyId: companyId,
      name: '${inv['invitee_name']}',
      phone: '${inv['invitee_phone']}',
      kind: 'cash',
      requestedBy: 'referral:${inv['referrer_id']}',
    );
    final next = <String, dynamic>{...inv, 'state': 'joined', 'submission_id': submission['id']};
    _store.put(type: inviteType, id: inviteId, payload: next);
    return next;
  }

  /// قيادة عمولة محتملة عند تحقيق شرط (بيع/شحن رصيد) — خلف العلم فقط.
  /// لا تُرحَّل أي قيمة محاسبية هنا؛ السجل للعرض والتقارير المستقبلية.
  Map<String, dynamic> recordCommission({
    required String companyId,
    required String referrerCustomerId,
    required int amountMinor,
    required String currency,
    required String reason,
  }) {
    if (!referralsEnabled) throw StateError('REFERRALS_DISABLED');
    if (amountMinor <= 0) throw StateError('COMMISSION_AMOUNT_INVALID');
    final id = 'com-$companyId-${DateTime.now().microsecondsSinceEpoch}';
    final row = {
      'id': id,
      'company_id': companyId,
      'referrer_id': referrerCustomerId,
      'amount_minor': amountMinor,
      'currency': currency,
      'reason': reason,
      'state': 'accrued', // accrued | payable | paid — القرار لاحقاً
      'created_at': DateTime.now().toIso8601String(),
    };
    _store.put(type: commissionType, id: id, payload: row);
    return row;
  }

  List<Map<String, dynamic>> invites(String companyId, {String? state}) =>
      _store
          .list(inviteType)
          .where((r) => r['company_id'] == companyId)
          .where((r) => state == null || r['state'] == state)
          .toList()
        ..sort((a, b) => '${b['created_at'] ?? ''}'.compareTo('${a['created_at'] ?? ''}'));

  Map<String, dynamic> referralReport(String companyId) {
    final rows = invites(companyId);
    final byState = <String, int>{};
    for (final r in rows) {
      byState[r['state'] as String? ?? '?'] =
          (byState[r['state'] as String? ?? '?'] ?? 0) + 1;
    }
    final commissions = _store
        .list(commissionType)
        .where((r) => r['company_id'] == companyId)
        .toList();
    return {
      'total_invites': rows.length,
      'by_state': byState,
      'top_referrers': _topReferrers(rows),
      'commissions_accrued': commissions.length,
    };
  }

  Map<String, int> _topReferrers(List<Map<String, dynamic>> rows) {
    final m = <String, int>{};
    for (final r in rows) {
      m['${r['referrer_name']}'] = (m['${r['referrer_name']}'] ?? 0) + 1;
    }
    final sorted = m.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return {for (final e in sorted.take(10)) e.key: e.value};
  }
}
