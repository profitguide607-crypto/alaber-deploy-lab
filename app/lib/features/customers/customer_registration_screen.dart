import 'package:flutter/material.dart';

import 'customer_registration.dart';

/// Legacy entry is not connected to an authoritative registration service.
/// Never generate, display or accept a local OTP on a customer-facing screen.
class CustomerRegistrationScreen extends StatelessWidget {
  const CustomerRegistrationScreen({
    super.key,
    this.config = const WhatsAppCloudConfig(),
  });

  final WhatsAppCloudConfig config;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('تسجيل عميل')),
    body: const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'التسجيل عبر واتساب غير متاح الآن. استخدم «حسابي».',
          textAlign: TextAlign.center,
        ),
      ),
    ),
  );
}
