import 'dart:convert';

/// ربط واتساب عبر Meta Cloud API: الإعدادات، بناء الرسائل، ردود تلقائية،
/// وتحقق الـ webhook. الشبكة معزولة خلف [WhatsAppTransport] لتُختبر بلا اتصال.
class WhatsAppConfig {
  const WhatsAppConfig({
    this.phoneNumberId = '',
    this.accessToken = '',
    this.verifyToken = '',
    this.wabaId = '',
    this.ownerPhone = '',
    this.templateName = 'alaber_otp_ar',
    this.templateLanguage = 'ar',
    this.autoReply = true,
  });

  final String phoneNumberId;
  final String accessToken;
  final String verifyToken;
  final String wabaId;
  final String ownerPhone;
  final String templateName;
  final String templateLanguage;
  final bool autoReply;

  static const WhatsAppConfig empty = WhatsAppConfig();

  bool get isConfigured =>
      phoneNumberId.trim().isNotEmpty && accessToken.trim().isNotEmpty;

  List<String> get missing => <String>[
    if (phoneNumberId.trim().isEmpty) 'WHATSAPP_PHONE_NUMBER_ID',
    if (accessToken.trim().isEmpty) 'WHATSAPP_ACCESS_TOKEN',
    if (verifyToken.trim().isEmpty) 'WHATSAPP_VERIFY_TOKEN',
    if (ownerPhone.trim().isEmpty) 'رقم المالك',
  ];

  Map<String, dynamic> toJson() => <String, dynamic>{
    'phoneNumberId': phoneNumberId,
    'accessToken': accessToken,
    'verifyToken': verifyToken,
    'wabaId': wabaId,
    'ownerPhone': ownerPhone,
    'templateName': templateName,
    'templateLanguage': templateLanguage,
    'autoReply': autoReply,
  };

  factory WhatsAppConfig.fromJson(Map<String, dynamic> json) => WhatsAppConfig(
    phoneNumberId: json['phoneNumberId']?.toString() ?? '',
    accessToken: json['accessToken']?.toString() ?? '',
    verifyToken: json['verifyToken']?.toString() ?? '',
    wabaId: json['wabaId']?.toString() ?? '',
    ownerPhone: json['ownerPhone']?.toString() ?? '',
    templateName: json['templateName']?.toString() ?? 'alaber_otp_ar',
    templateLanguage: json['templateLanguage']?.toString() ?? 'ar',
    autoReply: json['autoReply'] == true,
  );

  WhatsAppConfig copyWith({
    String? phoneNumberId,
    String? accessToken,
    String? verifyToken,
    String? wabaId,
    String? ownerPhone,
    bool? autoReply,
  }) => WhatsAppConfig(
    phoneNumberId: phoneNumberId ?? this.phoneNumberId,
    accessToken: accessToken ?? this.accessToken,
    verifyToken: verifyToken ?? this.verifyToken,
    wabaId: wabaId ?? this.wabaId,
    ownerPhone: ownerPhone ?? this.ownerPhone,
    templateName: templateName,
    templateLanguage: templateLanguage,
    autoReply: autoReply ?? this.autoReply,
  );

  /// تُعرض في الواجهة مقنّعة دائماً حتى لا يتسرب الرمز على الشاشة.
  String get maskedToken {
    final String t = accessToken.trim();
    if (t.length <= 8) return t.isEmpty ? '' : '••••';
    return '${t.substring(0, 4)}••••${t.substring(t.length - 4)}';
  }
}

/// تطبيع رقم يمني/خليجي إلى E.164 بلا علامة +.
/// 777408477 → 967777408477، 00967777408477 → 967777408477.
String normalizeWhatsAppNumber(String raw, {String defaultCountry = '967'}) {
  var digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.startsWith('00')) digits = digits.substring(2);
  if (digits.startsWith(defaultCountry) && digits.length > 9) return digits;
  if (digits.startsWith('0')) digits = digits.substring(1);
  if (digits.length == 9 && digits.startsWith('7')) {
    return '$defaultCountry$digits';
  }
  return digits;
}

/// ردود تلقائية مبنية على نية الرسالة — بلا نموذج خارجي، قابلة للاختبار.
class WhatsAppAutoReply {
  const WhatsAppAutoReply._();

  static const Map<String, String> rules = <String, String>{
    'سعر': 'تُعرض الأسعار والعملة المعتمدة لكل منتج في الكتالوج. حدّد المنتج المطلوب.',
    'توصيل': 'تتوفر فئات التوصيل وأسعارها من إدارة الشحن؛ لا يعتمد مبلغ قبل تأكيد الفئة والطلب.',
    'شحن': 'راجع حالة الشحنة المسجلة أو تواصل مع المسؤول؛ لا تتوفر مدة مؤكدة دون بيانات الشركة.',
    'طلب': 'راجع السلة وأكّد بيانات الطلب في التطبيق. المحادثة وحدها لا تؤكد إنشاء الطلب أو الدفع.',
    'مرتجع': 'يرجى مراجعة سياسة الشركة وموافقة المسؤول؛ لا تعتمد المحادثة قبول المرتجع أو رد المبلغ.',
    'أجل': 'الائتمان يتطلب مراجعة الصلاحيات والحد المعتمد في حساب الشركة.',
    'دوام': 'يرجى التواصل مع مسؤول الشركة لمعرفة ساعات العمل المعتمدة.',
  };
  static const String fallback =
      'يمكنك متابعة الطلب في التطبيق أو التواصل مع مسؤول الشركة. هذا رد آلي ولا يثبت استلاماً بشرياً أو موعد رد.';

  /// يعيد أول رد مطابق، أو الرد الافتراضي. `null` يعني لا رد (عند تعطيل الرد).
  static String? reply(String message, {bool enabled = true}) {
    if (!enabled) return null;
    final String text = message.trim();
    if (text.isEmpty) return fallback;
    for (final MapEntry<String, String> rule in rules.entries) {
      if (text.contains(rule.key)) return rule.value;
    }
    return fallback;
  }
}

class WhatsAppSendResult {
  const WhatsAppSendResult({
    required this.ok,
    this.messageId,
    this.errorCode,
    this.detail,
  });
  final bool ok;
  final String? messageId;
  final int? errorCode;
  final String? detail;

  @override
  String toString() => ok ? 'sent($messageId)' : 'failed($errorCode: $detail)';
}

class WhatsAppTransportResponse {
  const WhatsAppTransportResponse(this.statusCode, this.body);
  final int statusCode;
  final String body;
}

abstract class WhatsAppTransport {
  Future<WhatsAppTransportResponse> post(
    Uri url, {
    required Map<String, String> headers,
    required String body,
  });
}

class WhatsAppCloud {
  WhatsAppCloud({required this.config, required this.transport});
  final WhatsAppConfig config;
  final WhatsAppTransport transport;

  static final Uri endpoint = Uri.parse('https://graph.facebook.com/v21.0');

  Map<String, dynamic> _payload(String to, Map<String, dynamic> message) =>
      <String, dynamic>{
        'messaging_product': 'whatsapp',
        'recipient_type': 'individual',
        'to': normalizeWhatsAppNumber(to),
        ...message,
      };

  Future<WhatsAppSendResult> _send(
    String to,
    Map<String, dynamic> message,
  ) async {
    if (!config.isConfigured) {
      return const WhatsAppSendResult(
        ok: false,
        detail: 'لم تُضبط WHATSAPP_PHONE_NUMBER_ID / ACCESS_TOKEN',
      );
    }
    final WhatsAppTransportResponse res = await transport.post(
      endpoint.replace(path: '/v21.0/${config.phoneNumberId}/messages'),
      headers: <String, String>{
        'Authorization': 'Bearer ${config.accessToken}',
        'Content-Type': 'application/json',
      },
      body: jsonEncode(_payload(to, message)),
    );
    if (res.statusCode >= 200 && res.statusCode < 300) {
      String? id;
      try {
        final dynamic decoded = jsonDecode(res.body);
        final List? sent = (decoded is Map)
            ? decoded['messages'] as List?
            : null;
        if (sent != null && sent.isNotEmpty) {
          final Map? first = sent.first as Map?;
          id = first?['id']?.toString();
        }
      } catch (_) {}
      return WhatsAppSendResult(ok: true, messageId: id);
    }
    int? code;
    try {
      final dynamic decoded = jsonDecode(res.body);
      if (decoded is Map) {
        final Map? err = decoded['error'] as Map?;
        final dynamic raw = err?['code'];
        code = raw is int ? raw : int.tryParse('$raw');
      }
    } catch (_) {}
    return WhatsAppSendResult(ok: false, errorCode: code, detail: res.body);
  }

  /// رمز تحقق مخصّص للمنشأة (نفس قالب OTP المعتمد في Meta).
  Future<WhatsAppSendResult> sendOtp(String to, String code) =>
      _send(to, <String, dynamic>{
        'type': 'template',
        'template': <String, dynamic>{
          'name': config.templateName,
          'language': <String, String>{'code': config.templateLanguage},
          'components': <Map<String, dynamic>>[
            <String, dynamic>{
              'type': 'body',
              'parameters': <Map<String, String>>[
                <String, String>{'type': 'text', 'text': code},
              ],
            },
          ],
        },
      });

  Future<WhatsAppSendResult> sendText(String to, String text) =>
      _send(to, <String, dynamic>{
        'type': 'text',
        'text': <String, String>{'preview_url': 'false', 'body': text},
      });

  /// رد تلقائي على رسالة واردة إن كان مفعّلاً.
  Future<WhatsAppSendResult?> autoReply(String to, String incoming) async {
    final String? reply = WhatsAppAutoReply.reply(
      incoming,
      enabled: config.autoReply,
    );
    if (reply == null) return null;
    return sendText(to, reply);
  }

  /// تحقق webhook (GET) — يعيد challenge عند تطابق الرمز، وإلا null.
  static String? verifyWebhook({
    required String mode,
    required String token,
    required String challenge,
    required String expectedToken,
  }) {
    if (mode != 'subscribe') return null;
    if (expectedToken.trim().isEmpty) return null;
    if (token != expectedToken) return null;
    return challenge;
  }

  /// رسائل واردة من جسم webhook (POST).
  static List<({String from, String text, String profileName})> parseWebhook(
    Map<String, dynamic> body,
  ) {
    final out = <({String from, String text, String profileName})>[];
    final List? entries = body['entry'] as List?;
    if (entries == null) return out;
    for (final dynamic entry in entries) {
      final List? changes = (entry as Map?)?['changes'] as List?;
      if (changes == null) continue;
      for (final dynamic change in changes) {
        final Map? value = (change as Map?)?['value'] as Map?;
        final List? messages = value?['messages'] as List?;
        if (messages == null) continue;
        final List? contacts = value?['contacts'] as List?;
        String name = '';
        if (contacts != null && contacts.isNotEmpty) {
          final Map? contact = contacts.first as Map?;
          final Map? profile = contact?['profile'] as Map?;
          name = profile?['name']?.toString() ?? '';
        }
        for (final dynamic m in messages) {
          final Map? msg = m as Map?;
          final String? from = msg?['from']?.toString();
          final Map? text = msg?['text'] as Map?;
          if (from == null) continue;
          out.add((
            from: from,
            text: text?['body']?.toString() ?? '',
            profileName: name,
          ));
        }
      }
    }
    return out;
  }
}
