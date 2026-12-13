import 'package:app/features/connect/connect_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'ConnectStatus decodes camel case, defaults and feature flags safely',
    () {
      final value = ConnectStatus.fromJson({
        'merchantId': 'store-a',
        'connected': true,
        'isActive': 1,
        'assistantName': 'Noura',
        'assistantLocale': 'ye',
        'whatsappNumber': '967700000000',
        'features': {
          'assistant': true,
          'reports': false,
          'product_explainer': 1,
        },
        'knowledge': {
          'welcomeMessage': 'Welcome',
          'faqs': ['One'],
        },
      });

      expect(value.merchantId, 'store-a');
      expect(value.connected, isTrue);
      expect(value.isActive, isTrue);
      expect(value.assistantEnabled, isTrue);
      expect(value.assistantName, 'Noura');
      expect(value.featureEnabled('assistant'), isTrue);
      expect(value.featureEnabled('product_explainer'), isTrue);
      expect(value.featureEnabled('reports'), isFalse);
      expect(value.knowledge['welcomeMessage'], 'Welcome');
      expect(value.phoneNumberId, isNull);
      expect(value.oauthReady, isFalse);
    },
  );

  test('ConnectStatus fails closed for malformed or missing status fields', () {
    final value = ConnectStatus.fromJson({'features': [], 'knowledge': 'bad'});
    expect(value.connected, isFalse);
    expect(value.isActive, isFalse);
    expect(value.assistantEnabled, isFalse);
    expect(value.features, isEmpty);
    expect(value.knowledge, isEmpty);
    expect(value.assistantName, 'AlABER Assistant');
    expect(value.featureEnabled('assistant'), isFalse);
  });

  test('AssistantResponse tolerates absent optional product and actions', () {
    final empty = AssistantResponse.fromJson({});
    expect(empty.reply, isEmpty);
    expect(empty.suggestedActions, isEmpty);
    expect(empty.product, isNull);

    final populated = AssistantResponse.fromJson({
      'reply': 'The item is available.',
      'suggestedActions': [
        {'id': 'checkout', 'label': 'Continue'},
      ],
      'product': {'id': 'p-1'},
    });
    expect(populated.reply, 'The item is available.');
    expect(populated.suggestedActions, hasLength(1));
    expect(populated.product?['id'], 'p-1');
  });

  test('validates HTTPS URLs and normalizes common WhatsApp separators', () {
    expect(isValidHttpsUrl('https://store.example/api'), isTrue);
    expect(isValidHttpsUrl('http://store.example/api'), isFalse);
    expect(isValidHttpsUrl('https://user:secret@store.example'), isFalse);
    expect(isValidHttpsUrl('not a URL'), isFalse);

    expect(normalizeWhatsAppNumber('+967 700-000-000'), '+967700000000');
    expect(normalizeWhatsAppNumber('967700000000'), '967700000000');
    expect(normalizeWhatsAppNumber('00967700000000'), isNull);
    expect(normalizeWhatsAppNumber('123'), isNull);
  });
}
