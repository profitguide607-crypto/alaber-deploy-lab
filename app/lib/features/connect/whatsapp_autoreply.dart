/// WhatsApp auto-reply + FAQ matching for the owner/business number.
/// Pure Dart so it is fully unit-tested before any Meta credential exists.
library;

class FaqEntry {
  const FaqEntry({
    required this.id,
    required this.question,
    required this.answer,
    this.keywords = const <String>[],
  });

  final String id;
  final String question;
  final String answer;
  final List<String> keywords;
}

class AutoReplyRule {
  const AutoReplyRule({
    required this.id,
    required this.keywords,
    required this.answer,
    this.handoff = false,
  });

  final String id;
  final List<String> keywords;
  final String answer;

  /// Routes the conversation to the owner phone (human takes over).
  final bool handoff;
}

/// Normalizes Arabic/Latin text so "الشُكوى" / "شكوي" / "شكوى" all match.
String normalizeArabic(String input) {
  String s = input.trim().toLowerCase();
  const Map<String, String> map = <String, String>{
    'أ': 'ا', 'إ': 'ا', 'آ': 'ا', 'ٱ': 'ا', 'ى': 'ي', 'ئ': 'ي', 'ؤ': 'و',
    'ة': 'ه', 'ﻻ': 'لا',
  };
  map.forEach((String k, String v) => s = s.replaceAll(k, v));
  s = s.replaceAll('\u064B', '').replaceAll('\u064C', '').replaceAll('\u064D', '');
  s = s.replaceAll('\u064E', '').replaceAll('\u064F', '').replaceAll('\u0650', '');
  s = s.replaceAll('\u0651', '').replaceAll('\u0652', '').replaceAll('\u0640', '');
  s = s.replaceAll(RegExp(r'[^\w\u0600-\u06FF\s]'), ' ');
  return s.replaceAll(RegExp(r'\s+'), ' ').trim();
}

class AutoReplyEngine {
  AutoReplyEngine({
    required this.rules,
    this.faqs = const <FaqEntry>[],
    this.fallbackAnswer = 'وصلتنا رسالتك وسيرد عليك فريق المتجر قريبًا.',
    this.ownerPhone = '',
    this.openHour = 9,
    this.closeHour = 21,
  });

  final List<AutoReplyRule> rules;
  final List<FaqEntry> faqs;
  final String fallbackAnswer;
  final String ownerPhone;
  final int openHour;
  final int closeHour;

  static const List<String> handoffKeywords = <String>[
    'شكوي', 'شكوى', 'مدير', 'موظف', 'تمويل', 'حساب اجل', 'فاتوره', 'مشكله', 'اعتراض',
  ];

  static const Map<String, String> defaultFaq = <String, String>{
    'shipping': 'التوصيل داخل المدينة من يوم إلى يومين، وخارجها من يومين إلى أربعة أيام.',
    'payment': 'الدفع متاح نقدًا، وبطاقة، وتحويل بنكي، ودفع عند الاستلام.',
    'returns': 'يمكن الاسترجاع خلال ٧ أيام بشرط سلامة المنتج وتغليفه.',
    'credit': 'لتسجيل عميل آجل نحتاج الاسم التجاري وصورة السجل التجاري عبر رابط التسجيل.',
    'hours': 'أوقات الرد من ٩ صباحًا حتى ٩ مساءً، والرسائل بعد ذلك تُجاب صباحًا.',
  };

  bool isOpen(DateTime now) {
    final int h = now.hour;
    if (openHour == closeHour) return true;
    if (openHour < closeHour) return h >= openHour && h < closeHour;
    return h >= openHour || h < closeHour;
  }

  bool needsHandoff(String message) {
    final String n = normalizeArabic(message);
    for (final String keyword in handoffKeywords) {
      if (n.contains(normalizeArabic(keyword))) return true;
    }
    return false;
  }

  String handoffAnswer() {
    if (ownerPhone.trim().isEmpty) {
      return 'سيتواصل معك أحد موظفي المتجر من هذا الرقم خلال دقائق.';
    }
    return 'تم تحويل محادثتك إلى مسؤول المتجر، ويمكنك التواصل مباشرة على $ownerPhone.';
  }

  FaqEntry? bestFaq(String message) {
    final String n = normalizeArabic(message);
    if (n.isEmpty) return null;
    FaqEntry? best;
    int bestScore = 0;
    for (final FaqEntry faq in faqs) {
      int score = 0;
      for (final String keyword in faq.keywords) {
        final String k = normalizeArabic(keyword);
        if (k.isNotEmpty && n.contains(k)) score += k.length;
      }
      if (score > bestScore) {
        bestScore = score;
        best = faq;
      }
    }
    return best;
  }

  AutoReplyRule? bestRule(String message) {
    final String n = normalizeArabic(message);
    AutoReplyRule? best;
    int bestScore = 0;
    for (final AutoReplyRule rule in rules) {
      int score = 0;
      for (final String keyword in rule.keywords) {
        final String k = normalizeArabic(keyword);
        if (k.isNotEmpty && n.contains(k)) score += k.length;
      }
      if (score > bestScore) {
        bestScore = score;
        best = rule;
      }
    }
    return best;
  }

  /// Returns the reply text; never null (always something to send back).
  String reply(String message, {DateTime? now}) {
    final DateTime clock = now ?? DateTime.now();
    if (needsHandoff(message)) return handoffAnswer();

    final AutoReplyRule? rule = bestRule(message);
    if (rule != null) {
      if (rule.handoff) return handoffAnswer();
      return rule.answer;
    }

    final FaqEntry? faq = bestFaq(message);
    if (faq != null) return faq.answer;

    if (!isOpen(clock)) {
      return 'شكرًا لتواصلك. المتجر مغلق حاليًا (الدوام $openHour:00 – $closeHour:00). '
          '$fallbackAnswer';
    }
    return fallbackAnswer;
  }

  /// Greeting sent the moment a new customer registers from inside the store.
  String welcome({String name = '', bool credit = false}) {
    final String who = name.trim().isEmpty ? 'بك' : 'بك يا ${name.trim()}';
    final String tail = credit
        ? 'طلبك كعميل آجل: ننتظر صورة السجل التجاري والاسم التجاري لإكمال الاعتماد.'
        : 'حسابك كعميل نقدي جاهز، ويمكنك الطلب الآن.';
    return 'أهلًا $who في متجر العابر. $tail';
  }
}
