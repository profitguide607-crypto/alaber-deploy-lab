import 'package:flutter/material.dart';

/// Used only for intentional new-account enrollment, never at checkout.
Future<bool> confirmDuplicateContact(BuildContext context) async =>
  await showDialog<bool>(context: context, builder: (context) => AlertDialog(
    title: const Text('بيانات اتصال مستخدمة'),
    content: const Text('هذا الرقم أو البريد مسجل مسبقاً — هل تريد تسجيل حساب ثانٍ بنفس الرقم أو البريد؟'),
    actions: [
      TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('رجوع')),
      FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('المتابعة بحساب مستقل')),
    ],
  )) ?? false;
