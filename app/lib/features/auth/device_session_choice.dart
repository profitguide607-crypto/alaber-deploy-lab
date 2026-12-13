import 'package:flutter/material.dart';

/// The choice affects session restoration only, never customer records.
/// Device-bound accounts still require fresh biometric proof after reopening.
Future<bool?> chooseDeviceSession(
  BuildContext context, {
  bool deviceProof = true,
}) => showDialog<bool>(
  context: context,
  barrierDismissible: false,
  builder: (dialogContext) => AlertDialog(
    title: const Text('هل تريد تذكّر هذا الحساب؟'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'تذكّر الحساب على جهازك الشخصي، أو اختر جلسة مؤقتة على جهاز مشترك. بيانات حسابك محفوظة في الحالتين.',
        ),
        const SizedBox(height: 12),
        if (deviceProof)
          const Text(
            'سيظل تأكيد البصمة أو مفتاح المرور مطلوبًا عند فتح التطبيق مجددًا.',
          ),
        const ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text('استخدام جهاز مشترك'),
          children: [
            Text(
              'بصمة الجهاز تؤكد أحد مستخدميه المسجلين، ولا تميّز بين أشخاص يشتركون في قفل الجهاز نفسه. الجلسة المؤقتة لا تعزل أشخاصًا يعرفون قفل الجهاز؛ لا تحفظ مفاتيح حسابات خاصة على جهاز غير موثوق.',
            ),
          ],
        ),
      ],
    ),
    actions: [
      TextButton(
        key: const Key('device-session-cancel'),
        onPressed: () => Navigator.pop(dialogContext),
        child: const Text('إلغاء الدخول'),
      ),
      OutlinedButton(
        key: const Key('device-session-temporary'),
        onPressed: () => Navigator.pop(dialogContext, false),
        child: const Text('جلسة مؤقتة'),
      ),
      FilledButton(
        key: const Key('device-session-remember'),
        onPressed: () => Navigator.pop(dialogContext, true),
        child: const Text('تذكّر الحساب على جهازي'),
      ),
    ],
  ),
);
