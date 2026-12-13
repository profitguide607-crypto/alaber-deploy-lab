import 'dart:math';

import 'contact_identity.dart';

/// سجل الزوار/العملاء المحلي (المرحلة 2): معرّف عام فريد لكل زائر،
/// تحقّق من الاتصال مع السماح بالتكرار، وترقية الزائر إلى عميل نقدي بعد
/// أول عملية شراء. قواعد العمل هنا مفصولة عن الواجهة كي تُختبر مباشرة.
class CustomerRegistry {
  CustomerRegistry(this._lookup, this._save);

  /// دالة قراءة سجل عميل بهاتف مُطبَّع، أو null.
  final Map<String, dynamic>? Function(String phone) _lookup;

  /// دالة حفظ/تحديث سجل عميل (المفتاح هو رقم الهاتف المطبَّع).
  final void Function(String phone, Map<String, dynamic> row) _save;

  static final Random _rng = Random(0x7fffffff);

  /// تطبيع الهاتف: أرقام فقط، ثم إزالة مفتاح الدولة 967 أو الصفر البادئ
  /// حتى يُقارن الرقم بصيغة واحدة (9–10 أرقام) فلا يتكرر عميل بكتابة أخرى.
  static String normalizePhone(String raw) {
    var digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length == 12 && digits.startsWith('967')) {
      digits = digits.substring(3);
    }
    if (digits.length == 11 && digits.startsWith('967')) {
      digits = digits.substring(3);
    }
    if (digits.length == 10 && digits.startsWith('0')) {
      digits = digits.substring(1);
    }
    return digits;
  }

  /// هاتف يمني/دولي: 9 أو 10 أرقام بعد التطبيع.
  static bool isValidPhone(String raw) {
    final digits = normalizePhone(raw);
    return digits.length >= 9 && digits.length <= 10;
  }

  /// معرّف عام: تسلسل + لاحقة عشوائية، لا يتكرر في نفس المتجر.
  static String publicId(int sequence, {Random? random}) {
    final rng = random ?? _rng;
    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final suffix = List<String>.generate(
      4,
      (_) => alphabet[rng.nextInt(alphabet.length)],
    ).join();
    return 'V${sequence.toString().padLeft(6, '0')}-$suffix';
  }

  /// يُسجّل زائراً أو يرقّيه إلى عميل نقدي. يعيد السجل المحفوظ.
  /// يرفض الاتصال غير الصالح فقط، ولا يمنع الشراء عند التكرار.
  Map<String, dynamic> register({
    required String name,
    required String phone,
    required int sequence,
    required String companyId,
    String? randomSuffixSeed,
    String? ownerAccountId,
    bool createSeparate = false,
  }) {
    if (name.trim().isEmpty) {
      throw const FormatException('NAME_REQUIRED');
    }
    if (!ContactIdentity.valid(phone)) {
      throw const FormatException('PHONE_INVALID');
    }
    final normalized = ContactIdentity.normalize(phone);
    final candidate = _lookup(normalized);
    final existing =
        !createSeparate &&
            candidate?['company_id'] == companyId &&
            (ownerAccountId == null ||
                candidate?['owner_account_id'] == ownerAccountId)
        ? candidate
        : null;
    final row = <String, dynamic>{
      ...?existing,
      'id':
          existing?['id'] ??
          (ownerAccountId == null && !createSeparate
              ? 'cus-$companyId-$normalized'
              : 'cus-$companyId-${publicId(sequence, random: Random.secure())}'),
      'owner_account_id': ?ownerAccountId,
      'company_id': companyId,
      'name': name.trim(),
      'phone': normalized.contains('@') ? '' : normalized,
      'email': normalized.contains('@')
          ? normalized
          : (existing?['email'] ?? ''),
      'kind': existing == null ? 'cash' : (existing['kind'] ?? 'cash'),
      'public_id': existing?['public_id'] ?? publicId(sequence),
      'orders_count': ((existing?['orders_count'] as num?)?.toInt() ?? 0) + 1,
      'updated_at': DateTime.now().toIso8601String(),
    };
    _save(normalized, row);
    return row;
  }
}
