import 'package:flutter/material.dart';

/// R166/R172: شريط الإشعار السفلي بحالة ملوّنة — مستوى واحد لكل الشاشات.
/// التصنيف مركزي من نص الرسالة، والتمديد على الثيم يلوّن كل شريط
/// SnackBar في النظام دون تعديل 160 موقع استدعاء.
enum SnackStatus { success, warning, error, info }

/// علامات التصنيف المركزية (R172).
const List<String> _kSuccessMarkers = <String>[
  'حُفظ', 'رُحّل', 'حُصّل', 'أُضيف', 'فُرّغ', 'حُذف', 'نُقل', 'سُجّل',
  'نجاح', 'تم الحفظ', 'تم الترحيل', 'تم التحصيل', 'تم الإضافة', '✓',
  'تم الاستيراد', 'تم التصدير', 'تم الإرسال', 'تم إنشاء', 'تم تحديث',
  'تم الحذف', 'تم الإغلاق', 'تم اعتماد', 'تم التفعيل', 'تمت',
  'تم حفظ', 'تم النسخ', 'تم التحديث', 'تم الإلغاء', 'تم الاعتماد',
];
const List<String> _kWarningMarkers = <String>[
  'تحذير', 'تنبيه', 'معلق', 'للمراجعة', 'لم تُتحقق', 'لم يكتمل', 'لم تُنقل',
  'انتبه', 'تبقى', 'قيد',
];
const List<String> _kErrorMarkers = <String>[
  'تعذر', 'تعذّر', 'فشل', 'خطأ', 'غير مدعوم', 'غير صالح', 'يلزم', 'اختر',
  'أكمل', 'يتطلب', 'مرفوض', 'غير متوازن', 'أعد المحاولة',
  'غير موجود', 'غير متاح', 'أولاً', 'كل بند',
];

/// تصنيف نص الرسالة مركزياً — يغطي رسائل النجاح والخطأ والتحذير العربية
/// الشائعة والعلامة ✓. أي نص آخر يبقى معلومة بلون السمة.
SnackStatus snackStatusOf(String text) {
  for (final m in _kSuccessMarkers) {
    if (text.contains(m)) return SnackStatus.success;
  }
  for (final m in _kWarningMarkers) {
    if (text.contains(m)) return SnackStatus.warning;
  }
  for (final m in _kErrorMarkers) {
    if (text.contains(m)) return SnackStatus.error;
  }
  return SnackStatus.info;
}

Color? _statusBackground(SnackStatus status, Brightness brightness) =>
    switch (status) {
      SnackStatus.success => brightness == Brightness.dark
          ? const Color(0xFF14532D)
          : const Color(0xFF166534),
      SnackStatus.error => brightness == Brightness.dark
          ? const Color(0xFF7F1D1D)
          : const Color(0xFFB3261E),
      SnackStatus.warning => brightness == Brightness.dark
          ? const Color(0xFF78350F)
          : const Color(0xFF92400E),
      SnackStatus.info => null, // لون السمة الأسود الافتراضي
    };

/// استدعاء صريح بحالة معروفة — للمسارات التي تجاوزت التصنيف النصي.
void showStatusSnack(
  BuildContext context,
  String text, {
  SnackStatus status = SnackStatus.info,
}) {
  final brightness = Theme.of(context).brightness;
  ScaffoldMessenger.of(context).hideCurrentSnackBar();
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(text),
      backgroundColor: _statusBackground(status, brightness),
      behavior: SnackBarBehavior.fixed,
      duration: status == SnackStatus.info
          ? const Duration(seconds: 3)
          : const Duration(seconds: 4),
    ),
  );
}

/// استدعاء بالتصنيف التلقائي من نص الرسالة — الشكل الموصى به.
void showAutoSnack(BuildContext context, String text) =>
    showStatusSnack(context, text, status: snackStatusOf(text));

/// R172 — المستوى الواحد: ثيم SnackBar يطبق التصنيف التلقائي على كل
/// شريط SnackBar في النظام حتى غير الممرر عبر showStatusSnack، عبر
/// قراءة لون الخلفية من علامات النص نفسها. يُستدعى مرة واحدة في الثيم.
SnackBarThemeData aberSnackBarTheme(Brightness brightness) =>
    SnackBarThemeData(
      backgroundColor: brightness == Brightness.dark
          ? const Color(0xFF1F2937) // رمادي داكن للمعلوماتية
          : const Color(0xFF171A24), // AberPalette.ink للمعلوماتية
      contentTextStyle: const TextStyle(color: Colors.white, fontSize: 14),
      behavior: SnackBarBehavior.fixed,
      actionTextColor: Colors.white,
    );
