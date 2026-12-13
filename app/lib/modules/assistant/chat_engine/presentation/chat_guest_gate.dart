import '../../../../core/local_offline/local_offline_config.dart';

import 'package:phone_numbers_parser/phone_numbers_parser.dart';

import '../../../../core/widgets/international_phone_field.dart';

import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../../core/routing/app_preferences.dart';
import '../../../../core/session/session_providers.dart';
import '../../../messaging/infrastructure/messaging_provider.dart';

class ChatGuestGate extends ConsumerStatefulWidget {
  const ChatGuestGate({super.key});
  @override
  ConsumerState<ChatGuestGate> createState() => _ChatGuestGateState();
}

class _ChatGuestGateState extends ConsumerState<ChatGuestGate> {
  final name = TextEditingController(),
      phone = TextEditingController(),
      code = TextEditingController();
  String? challenge, error, boundCompany, boundBase;
  Object? boundSession;
  IsoCode country = IsoCode.YE;
  bool busy = false;
  String? device;
  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    code.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy) return;
    final company = ref.read(selectedCompanyProvider);
    if (company == null) {
      setState(() => error = 'اختر الشركة أولًا.');
      return;
    }
    final actor = ref.read(sessionProvider).asData?.value;
    if (actor == null ||
        !actor.isGuest ||
        !actor.hasPermissionFor(company, 'screen:chat')) {
      return;
    }
    final settings = ref.read(networkSettingsProvider);
    final startBase = settings.effectiveApiBaseUrl;
    if (localOfflineReview || !settings.allowsNetwork) {
      setState(() => error = 'دردشة الزائر غير متاحة دون اتصال. سجّل الدخول.');
      return;
    }
    if (challenge != null &&
        (boundCompany != company ||
            boundBase != startBase ||
            !identical(actor, boundSession))) {
      setState(() {
        challenge = null;
        code.clear();
        error = 'ابدأ الطلب من جديد';
      });
      return;
    }
    String? normalized;
    if (challenge == null) {
      try {
        normalized = internationalPhone(phone.text, country);
      } catch (_) {
        setState(() => error = 'تحقق من البلد ورقم الهاتف');
        return;
      }
      if (name.text.trim().length < 2) {
        setState(() => error = 'اكتب اسمك');
        return;
      }
    }
    bool current() =>
        mounted &&
        identical(actor, ref.read(sessionProvider).asData?.value) &&
        ref.read(networkSettingsProvider).allowsNetwork &&
        ref.read(selectedCompanyProvider) == company &&
        ref.read(networkSettingsProvider).effectiveApiBaseUrl == startBase;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final base = ref.read(networkSettingsProvider).effectiveApiBaseUrl,
          uri = Uri.parse(base);
      if (uri.scheme != 'https' &&
          !['localhost', '127.0.0.1', '::1'].contains(uri.host)) {
        throw StateError('tls_required');
      }
      const storage = FlutterSecureStorage();
      device ??= await storage.read(key: 'chat-device-v2');
      device ??= base64UrlEncode(
        List.generate(32, (_) => Random.secure().nextInt(256)),
      );
      if (!current()) return;
      await storage.write(key: 'chat-device-v2', value: device);
      if (!current()) return;
      final client = Dio(
        BaseOptions(
          baseUrl: base,
          followRedirects: false,
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 20),
        ),
      );
      try {
        if (challenge == null) {
          final result = await client.post<dynamic>(
            '/companies/${Uri.encodeComponent(company)}/chat-identity/challenge',
            data: {'name': name.text, 'phone': normalized, 'device': device},
          );
          if (!current()) return;
          final id = (result.data as Map)['challenge_id'];
          if (id is! String || id.trim().isEmpty) {
            throw const FormatException('challenge');
          }
          challenge = id;
          boundCompany = company;
          boundBase = base;
          boundSession = actor;
        } else {
          final result = await client.post<dynamic>(
            '/companies/${Uri.encodeComponent(company)}/chat-identity/verify',
            data: {
              'challenge_id': challenge,
              'code': code.text,
              'device': device,
            },
          );
          if (!current()) return;
          final data = Map<String, dynamic>.from(result.data as Map);
          data['company'] = company;
          data['base'] = base;
          await storage.write(
            key: 'chat-guest-$company',
            value: jsonEncode(data),
          );
          if (mounted) ref.invalidate(messagingProvider);
        }
      } finally {
        client.close(force: true);
      }
    } catch (_) {
      if (current()) {
        error = challenge == null
            ? 'تعذر بدء دردشة الزائر'
            : 'تعذر التحقق من الرمز';
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(networkSettingsProvider);
    if (localOfflineReview || !settings.allowsNetwork) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'دردشة الزائر تحتاج اتصالًا.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return Center(
      child: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 430),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.verified_user_outlined, size: 42),
                const Text(
                  'دردشة الزائر',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 22),
                ),
                const Text('هذا المسار لا يثبت ملكية الهاتف.'),
                TextField(
                  controller: name,
                  enabled: !busy && challenge == null,
                  decoration: const InputDecoration(labelText: 'الاسم الكامل'),
                ),
                InternationalPhoneField(
                  controller: phone,
                  country: country,
                  onCountry: (v) => setState(() => country = v),
                  label: 'رقم الهاتف',
                  enabled: !busy && challenge == null,
                ),
                if (challenge != null) ...[
                  const Text(
                    'اطلب الرمز من مسؤول السيرفر المحلي. لا يظهر هنا ولا يُرسل عبر SMS.',
                  ),
                  TextField(
                    controller: code,
                    maxLength: 6,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'رمز التحقق المحلي',
                    ),
                  ),
                ],
                if (error != null)
                  Text(error!, style: const TextStyle(color: Colors.red)),
                FilledButton(
                  onPressed: busy ? null : submit,
                  child: Text(
                    busy
                        ? 'انتظر…'
                        : challenge == null
                        ? 'متابعة'
                        : 'تحقق وابدأ الدردشة',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
