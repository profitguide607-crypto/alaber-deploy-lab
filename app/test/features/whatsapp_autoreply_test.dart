import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/connect/whatsapp_autoreply.dart';

void main() {
  final DateTime open = DateTime(2026, 10, 27, 12);
  final DateTime closed = DateTime(2026, 10, 27, 2);

  AutoReplyEngine engine({String owner = '+966500000000', List<AutoReplyRule>? rules}) =>
      AutoReplyEngine(
        rules: rules ?? <AutoReplyRule>[
          const AutoReplyRule(
            id: 'greet',
            keywords: <String>['السلام', 'مرحبا', 'هلا'],
            answer: 'وعليكم السلام ورحمة الله، كيف نساعدك؟',
          ),
          const AutoReplyRule(
            id: 'order',
            keywords: <String>['طلبي', 'الطلب', 'تتبع'],
            answer: 'أرسل رقم الطلب ونرسل لك حالة الشحنة فورًا.',
          ),
        ],
        faqs: const <FaqEntry>[
          FaqEntry(
            id: 'shipping',
            question: 'كم مدة التوصيل؟',
            answer: 'من يوم إلى أربعة أيام حسب المدينة.',
            keywords: <String>['التوصيل', 'الشحن', 'مدة'],
          ),
          FaqEntry(
            id: 'returns',
            question: 'الاسترجاع',
            answer: 'الاسترجاع خلال ٧ أيام.',
            keywords: <String>['استرجاع', 'ارجاع'],
          ),
        ],
        ownerPhone: owner,
      );

  group('normalizeArabic', () {
    test('unifies alef/ya/ta-marbuta and strips diacritics', () {
      expect(normalizeArabic('أهلاً وسهلاً'), 'اهلا وسهلا');
      expect(normalizeArabic('مُشْكِلَة'), 'مشكله');
      expect(normalizeArabic('شكوى'), 'شكوي');
      expect(normalizeArabic('  التوصيل   سريع '), 'التوصيل سريع');
    });
  });

  group('rule matching', () {
    test('greeting rule answers', () {
      expect(engine().reply('السلام عليكم', now: open),
          'وعليكم السلام ورحمة الله، كيف نساعدك؟');
    });
    test('diacritics do not break matching', () {
      expect(engine().reply('السَّلام عليكم', now: open), contains('وعليكم السلام'));
    });
    test('order rule wins for tracking questions', () {
      expect(engine().reply('أين طلبي؟', now: open), contains('رقم الطلب'));
    });
  });

  group('FAQ fallback', () {
    test('shipping FAQ is reachable', () {
      expect(engine().reply('كم مدة التوصيل للرياض', now: open), contains('أربعة أيام'));
    });
    test('unknown question uses the fallback during open hours', () {
      expect(engine().reply('هل عندكم لون أزرق', now: open),
          'وصلتنا رسالتك وسيرد عليك فريق المتجر قريبًا.');
    });
    test('outside hours the closed notice is prepended', () {
      final String reply = engine().reply('هل عندكم لون أزرق', now: closed);
      expect(reply, contains('المتجر مغلق'));
      expect(reply, contains('9:00'));
    });
  });

  group('owner handoff', () {
    test('complaint keywords route to the owner number', () {
      final String reply = engine().reply('عندي شكوى على الطلب', now: open);
      expect(reply, contains('+966500000000'));
      expect(engine().needsHandoff('أريد المدير'), isTrue);
      expect(engine().needsHandoff('كم السعر'), isFalse);
    });
    test('handoff without an owner phone still answers politely', () {
      expect(engine(owner: '').reply('أريد المدير', now: open), contains('أحد موظفي المتجر'));
    });
    test('a handoff rule behaves like a handoff keyword', () {
      final AutoReplyEngine e = engine(rules: <AutoReplyRule>[
        const AutoReplyRule(
          id: 'credit', keywords: <String>['تقسيط'], answer: 'ignored', handoff: true),
      ]);
      expect(e.reply('أبغى تقسيط', now: open), contains('+966500000000'));
    });
  });

  group('hours', () {
    test('open window is 9..21 and overnight windows work', () {
      expect(engine().isOpen(DateTime(2026, 10, 27, 9)), isTrue);
      expect(engine().isOpen(DateTime(2026, 10, 27, 20, 59)), isTrue);
      expect(engine().isOpen(DateTime(2026, 10, 27, 21)), isFalse);
      final AutoReplyEngine overnight =
          AutoReplyEngine(rules: const <AutoReplyRule>[], openHour: 22, closeHour: 4);
      expect(overnight.isOpen(DateTime(2026, 10, 27, 23)), isTrue);
      expect(overnight.isOpen(DateTime(2026, 10, 27, 3)), isTrue);
      expect(overnight.isOpen(DateTime(2026, 10, 27, 12)), isFalse);
    });
  });

  group('welcome', () {
    test('cash and credit welcomes differ and mention the right path', () {
      expect(engine().welcome(name: 'سالم'), contains('سالم'));
      expect(engine().welcome(name: 'سالم'), contains('عميل نقدي'));
      expect(engine().welcome(credit: true), contains('السجل التجاري'));
      expect(engine().fallbackAnswer, isNotEmpty);
    });
  });
}
