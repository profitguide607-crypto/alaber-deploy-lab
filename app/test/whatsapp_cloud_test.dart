import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/connect/whatsapp_cloud.dart';

class _FakeTransport implements WhatsAppTransport {
  _FakeTransport(this.status, this.body);
  final int status;
  final String body;
  Uri? lastUrl;
  Map<String, String>? lastHeaders;
  String? lastBody;
  int calls = 0;

  @override
  Future<WhatsAppTransportResponse> post(
    Uri url, {
    required Map<String, String> headers,
    required String body,
  }) async {
    calls++;
    lastUrl = url;
    lastHeaders = headers;
    lastBody = body;
    return WhatsAppTransportResponse(status, this.body);
  }
}

void main() {
  const WhatsAppConfig cfg = WhatsAppConfig(
    phoneNumberId: '123456',
    accessToken: 'ATOKEN-abcdefgh',
    verifyToken: 'verify-me',
    ownerPhone: '967777408477',
  );

  test('رقم المالك 777 408 477 يُطبَّع إلى 967777408477', () {
    expect(normalizeWhatsAppNumber('777 408 477'), '967777408477');
    expect(normalizeWhatsAppNumber('+967 777 408 477'), '967777408477');
    expect(normalizeWhatsAppNumber('00967 777408477'), '967777408477');
    expect(normalizeWhatsAppNumber('0777408477'), '967777408477');
  });

  test('الرمز لا يظهر كاملاً في الواجهة', () {
    expect(cfg.maskedToken, 'ATOK••••efgh');
    expect(cfg.maskedToken.contains('TOKEN-abc'), isFalse);
    expect(cfg.isConfigured, isTrue);
    expect(
      WhatsAppConfig.empty.missing,
      containsAll(<String>[
        'WHATSAPP_PHONE_NUMBER_ID',
        'WHATSAPP_ACCESS_TOKEN',
      ]),
    );
  });

  test('إرسال قالب OTP يبني payload Meta صحيحاً', () async {
    final t = _FakeTransport(200, '{"messages":[{"id":"wamid.TEST1"}]}');
    final r = await WhatsAppCloud(
      config: cfg,
      transport: t,
    ).sendOtp('777408477', '482913');
    expect(r.ok, isTrue);
    expect(r.messageId, 'wamid.TEST1');
    expect(
      t.lastUrl.toString(),
      'https://graph.facebook.com/v21.0/123456/messages',
    );
    expect(t.lastHeaders!['Authorization'], 'Bearer ATOKEN-abcdefgh');
    expect(r.errorCode, isNull);
    final p = jsonDecode(t.lastBody!) as Map<String, dynamic>;
    expect(p['to'], '967777408477');
    expect(p['type'], 'template');
    expect(p['template']['name'], 'alaber_otp_ar');
    expect(p['template']['components'][0]['parameters'][0]['text'], '482913');
  });

  test('فشل Meta يُعاد كرمز خطأ بلا استثناء', () async {
    final t = _FakeTransport(
      400,
      '{"error":{"code":131026,"message":"Recipient not on WhatsApp"}}',
    );
    final r = await WhatsAppCloud(
      config: cfg,
      transport: t,
    ).sendText('777408477', 'مرحبا');
    expect(r.ok, isFalse);
    expect(r.errorCode, 131026);
  });

  test('بلا إعدادات لا تُرسل أي طلب شبكي', () async {
    final t = _FakeTransport(200, '{}');
    final r = await WhatsAppCloud(
      config: WhatsAppConfig.empty,
      transport: t,
    ).sendText('777408477', 'x');
    expect(r.ok, isFalse);
    expect(t.calls, 0, reason: 'لا اتصال بلا مفاتيح');
  });

  test('الرد التلقائي يغطي الأسعار والتوصيل والمرتجعات', () {
    final price = WhatsAppAutoReply.reply('كم سعر الشامبو؟');
    expect(price, contains('العملة المعتمدة لكل منتج'));
    expect(price, isNot(contains('ريال يمني')));
    expect(
      WhatsAppAutoReply.reply('التوصيل كم؟'),
      contains('تأكيد الفئة والطلب'),
    );
    final returns = WhatsAppAutoReply.reply('أريد مرتجع');
    expect(returns, contains('سياسة الشركة وموافقة المسؤول'));
    expect(returns, isNot(contains('7 أيام')));
    expect(
      WhatsAppAutoReply.reply('أريد حساب أجل'),
      contains('مراجعة الصلاحيات'),
    );
    expect(WhatsAppAutoReply.reply('كلام آخر'), WhatsAppAutoReply.fallback);
    expect(WhatsAppAutoReply.reply('سعر', enabled: false), isNull);
  });

  test('تحقق webhook: يقبل الرمز الصحيح فقط', () {
    expect(
      WhatsAppCloud.verifyWebhook(
        mode: 'subscribe',
        token: 'verify-me',
        challenge: '987',
        expectedToken: 'verify-me',
      ),
      '987',
    );
    expect(
      WhatsAppCloud.verifyWebhook(
        mode: 'subscribe',
        token: 'wrong',
        challenge: '987',
        expectedToken: 'verify-me',
      ),
      isNull,
    );
    expect(
      WhatsAppCloud.verifyWebhook(
        mode: 'subscribe',
        token: 'verify-me',
        challenge: '987',
        expectedToken: '',
      ),
      isNull,
    );
  });

  test('قراءة رسالة واردة من جسم webhook', () {
    final body = jsonDecode('''
    {"entry":[{"changes":[{"value":{"contacts":[{"profile":{"name":"شريف"}}],
    "messages":[{"from":"967777408477","text":{"body":"كم السعر"}}]}}]}]}
    ''') as Map<String, dynamic>;
    final parsed = WhatsAppCloud.parseWebhook(body);
    expect(parsed.length, 1);
    expect(parsed.first.from, '967777408477');
    expect(parsed.first.text, 'كم السعر');
    expect(parsed.first.profileName, 'شريف');
  });
}
