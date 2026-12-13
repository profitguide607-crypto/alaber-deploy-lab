/// In-store WhatsApp customer registration (pure Dart, no Flutter).
/// Guest browsing stays exactly as before: nothing here blocks the guest cart.
library;

enum CustomerKind { cash, credit }

enum RegistrationStatus {
  pendingOtp,
  otpVerified,
  pendingDocuments,
  pendingReview,
  approved,
  rejected,
}

const Map<CustomerKind, String> customerKindLabelAr = <CustomerKind, String>{
  CustomerKind.cash: 'عميل نقدي',
  CustomerKind.credit: 'عميل آجل',
};

const Map<RegistrationStatus, String> registrationStatusLabelAr =
    <RegistrationStatus, String>{
  RegistrationStatus.pendingOtp: 'بانتظار رمز التحقق',
  RegistrationStatus.otpVerified: 'تم التحقق من الرقم',
  RegistrationStatus.pendingDocuments: 'بانتظار وثيقة السجل التجاري',
  RegistrationStatus.pendingReview: 'بانتظار مراجعة الإدارة',
  RegistrationStatus.approved: 'معتمد',
  RegistrationStatus.rejected: 'مرفوض',
};

/// Meta WhatsApp Cloud API configuration placeholders.
/// Values come from environment / admin settings — never hard-coded here.
class WhatsAppCloudConfig {
  const WhatsAppCloudConfig({
    this.graphBaseUrl = 'https://graph.facebook.com/v21.0',
    this.phoneNumberId = '',
    this.wabaId = '',
    this.accessToken = '',
    this.otpTemplateName = 'alaber_otp_ar',
    this.templateLanguage = 'ar',
    this.ownerPhone = '',
    this.verifyToken = '',
  });

  final String graphBaseUrl;
  final String phoneNumberId;
  final String wabaId;
  final String accessToken;
  final String otpTemplateName;
  final String templateLanguage;
  final String ownerPhone;
  final String verifyToken;

  bool get isOtpReady =>
      phoneNumberId.isNotEmpty && accessToken.isNotEmpty && otpTemplateName.isNotEmpty;

  /// Phone-number-only onboarding is possible once the owner number is set;
  /// the business then answers from its own WhatsApp number.
  bool get isOwnerRoutingReady => PhoneNumber.normalize(ownerPhone) != null;
}

class PhoneNumber {
  const PhoneNumber._();

  /// Dial codes for the markets AlABER serves. Extend as needed.
  static const Map<String, String> dialCodes = <String, String>{
    'SA': '966',
    'AE': '971',
    'EG': '20',
    'KW': '965',
    'QA': '974',
    'BH': '973',
    'OM': '968',
    'JO': '962',
    'IQ': '964',
    'SD': '249',
    'YE': '967',
    'MA': '212',
    'DZ': '213',
    'TN': '216',
    'LY': '218',
    'TR': '90',
  };

  /// Returns E.164 (`+966551234567`) or null when the input cannot be a phone.
  static String? normalize(String raw, {String defaultCountry = 'SA'}) {
    String value = raw.trim();
    if (value.isEmpty) return null;
    value = value.replaceAll(RegExp(r'[\s\-()./]'), '');
    if (value.startsWith('00')) value = '+${value.substring(2)}';
    String digits = value.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return null;

    final String dial = dialCodes[defaultCountry.toUpperCase()] ?? '966';
    if (!value.startsWith('+')) {
      if (digits.startsWith('0')) {
        digits = dial + digits.substring(1);
      } else if (digits.length <= 9) {
        digits = dial + digits;
      } else if (!digits.startsWith(dial) && digits.length > 9) {
        digits = dial + digits;
      }
    }
    if (digits.length < 8 || digits.length > 15) return null;
    return '+$digits';
  }

  static String pretty(String e164) {
    final String? normal = normalize(e164);
    if (normal == null) return e164;
    final String digits = normal.substring(1);
    if (digits.startsWith('966') && digits.length == 12) {
      return '+966 ${digits.substring(3, 5)} ${digits.substring(5, 8)} ${digits.substring(8)}';
    }
    return normal;
  }

  static String? countryOf(String e164) {
    final String? normal = normalize(e164);
    if (normal == null) return null;
    final String digits = normal.substring(1);
    String? best;
    for (final MapEntry<String, String> entry in dialCodes.entries) {
      if (digits.startsWith(entry.value)) {
        if (best == null || entry.value.length > dialCodes[best]!.length) best = entry.key;
      }
    }
    return best;
  }
}

class OtpChallenge {
  OtpChallenge({
    required this.code,
    required this.sentAt,
    required this.expiresAt,
    this.attempts = 0,
  });

  final String code;
  final DateTime sentAt;
  final DateTime expiresAt;
  int attempts;

  static const int maxAttempts = 5;
  static const Duration ttl = Duration(minutes: 10);
  static const Duration resendCooldown = Duration(seconds: 60);

  bool isExpired(DateTime now) => !now.isBefore(expiresAt);
  bool get isExhausted => attempts >= maxAttempts;

  bool canResend(DateTime now) => now.difference(sentAt) >= resendCooldown;

  bool verify(String input, DateTime now) {
    if (isExpired(now) || isExhausted) return false;
    attempts += 1;
    final String a = input.trim();
    return a.isNotEmpty && a == code;
  }

  static String generate(String seed) {
    // Deterministic per-seed 6-digit code; the real OTP is generated server-side
    // and only its hash is stored (x7_customer_registrations.otp_hash).
    int hash = 17;
    for (final int unit in seed.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    return (hash % 900000 + 100000).toString();
  }
}

class RegistrationIssue {
  const RegistrationIssue(this.field, this.code, this.message);
  final String field;
  final String code;
  final String message;
  @override
  String toString() => '$code:$field';
}

class CustomerRegistration {
  CustomerRegistration({
    required this.phoneE164,
    this.displayName = '',
    this.kind = CustomerKind.cash,
    this.status = RegistrationStatus.pendingOtp,
    this.tradeName = '',
    this.commercialRegistrationNo = '',
    this.crDocumentKey = '',
    this.customerId,
    this.rejectionReason = '',
    this.otp,
  });

  final String phoneE164;
  String displayName;
  CustomerKind kind;
  RegistrationStatus status;
  String tradeName;
  String commercialRegistrationNo;
  String crDocumentKey;
  String? customerId;
  String rejectionReason;
  OtpChallenge? otp;

  static const int minTradeNameLength = 3;

  bool get needsDocuments => kind == CustomerKind.credit && status != RegistrationStatus.approved;

  bool get isApproved => status == RegistrationStatus.approved;

  /// Cash customers land straight in the customer ledger after OTP; credit
  /// customers must supply a trade name plus a commercial-registration document.
  static CustomerRegistration start({
    required String phone,
    String displayName = '',
    CustomerKind kind = CustomerKind.cash,
    DateTime? now,
    String defaultCountry = 'SA',
  }) {
    final String? normal = PhoneNumber.normalize(phone, defaultCountry: defaultCountry);
    if (normal == null) {
      throw ArgumentError.value(phone, 'phone', 'رقم غير صالح');
    }
    final DateTime clock = now ?? DateTime.now().toUtc();
    return CustomerRegistration(
      phoneE164: normal,
      displayName: displayName,
      kind: kind,
      otp: OtpChallenge(
        code: OtpChallenge.generate('$normal:${clock.millisecondsSinceEpoch ~/ 60000}'),
        sentAt: clock,
        expiresAt: clock.add(OtpChallenge.ttl),
      ),
    );
  }

  bool verifyOtp(String code, {DateTime? now}) {
    final OtpChallenge? challenge = otp;
    if (challenge == null) return false;
    final bool ok = challenge.verify(code, now ?? DateTime.now().toUtc());
    if (!ok) return false;
    if (kind == CustomerKind.cash) {
      status = RegistrationStatus.approved;
    } else {
      status = RegistrationStatus.otpVerified;
    }
    return true;
  }

  List<RegistrationIssue> submitCreditDocuments() {
    final List<RegistrationIssue> issues = <RegistrationIssue>[];
    if (kind != CustomerKind.credit) return issues;
    if (tradeName.trim().length < minTradeNameLength) {
      issues.add(const RegistrationIssue(
          'tradeName', 'TRADE_NAME_REQUIRED', 'الاسم التجاري مطلوب (٣ أحرف على الأقل)'));
    }
    if (crDocumentKey.trim().isEmpty) {
      issues.add(const RegistrationIssue(
          'crDocument', 'CR_DOCUMENT_REQUIRED', 'ارفع صورة السجل التجاري'));
    }
    if (issues.isEmpty) status = RegistrationStatus.pendingReview;
    return issues;
  }

  bool approve({String customerId = ''}) {
    if (kind == CustomerKind.credit && (crDocumentKey.isEmpty || tradeName.isEmpty)) {
      return false;
    }
    if (customerId.isNotEmpty) this.customerId = customerId;
    status = RegistrationStatus.approved;
    return true;
  }

  bool reject(String reason) {
    if (status == RegistrationStatus.approved) return false;
    rejectionReason = reason.trim();
    status = RegistrationStatus.rejected;
    return true;
  }

  /// Ledger the customer is posted to once approved.
  String get ledgerTarget => kind == CustomerKind.credit ? 'customers_credit' : 'customers_cash';

  /// Meta Cloud API payload for the OTP message (template with one body param).
  Map<String, dynamic> otpMessagePayload() {
    final OtpChallenge? challenge = otp;
    return <String, dynamic>{
      'messaging_product': 'whatsapp',
      'to': phoneE164.replaceAll('+', ''),
      'type': 'template',
      'template': <String, dynamic>{
        'name': 'alaber_otp_ar',
        'language': <String, String>{'code': 'ar'},
        'components': <Map<String, dynamic>>[
          <String, dynamic>{
            'type': 'body',
            'parameters': <Map<String, String>>[
              <String, String>{'type': 'text', 'text': challenge?.code ?? ''},
            ],
          },
        ],
      },
    };
  }
}
