import 'package:flutter_test/flutter_test.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/modules/assistant/domain/assistant_context.dart';
import 'package:app/modules/assistant/domain/assistant_contracts.dart';
import 'package:app/modules/assistant/domain/assistant_intent.dart';
import 'package:app/modules/assistant/domain/assistant_follow_up.dart';
import 'package:app/modules/assistant/domain/assistant_operational_knowledge.dart';
import 'package:app/modules/assistant/infrastructure/assistant_product_knowledge.dart';

class ReadFixture implements LocalEntityStore {
  final List<Map<String, dynamic>> products = [];
  @override
  Map<String, dynamic>? get(String type, String id) => type == 'warehouse'
      ? {'company_id': 'c'}
      : type == 'currency'
      ? {'minor_unit': 0}
      : null;
  @override
  List<Map<String, dynamic>> list(String type) =>
      type == 'product' ? products : [];
  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('No DB, writes or network');
}

AssistantScope scope([Set<String> p = const {'catalog:read'}]) =>
    AssistantScope(user: 'u', company: 'c', warehouse: 'w', permissions: p);
Map<String, dynamic> product(int i) => {
  'id': 'p$i',
  'company_id': 'c',
  'warehouse_id': 'w',
  'published': true,
  'state': 'published',
  'name_ar': 'صنف $i',
  'sku': 'ITEM-TEST-$i',
  'price_minor': 100,
  'currency': 'YER',
};
void main() {
  test('administrative catalog shares existing store context', () {
    expect(assistantScreen('/admin/catalog'), AssistantScreen.store);
    expect(assistantScreen('/admin/accounts'), AssistantScreen.reports);
  });
  for (final screen in AssistantScreen.values) {
    test('bounded unique permission-aware suggestions: ${screen.name}', () {
      final prompts = assistantPrompts(screen, scope());
      expect(prompts.length, lessThanOrEqualTo(4));
      expect(prompts.map((p) => p.text).toSet().length, prompts.length);
      expect(
        prompts.every(
          (p) =>
              p.permission == null ||
              scope().permissions.contains(p.permission),
        ),
        isTrue,
      );
    });
  }
  test('query strings and document identity never become prompts', () {
    expect(
      assistantScreen('/cart?customer=hidden&company=other'),
      AssistantScreen.cart,
    );
    expect(
      assistantPrompts(
        assistantScreen('/unrecognized/hidden'),
        scope(),
      ).any((p) => p.text.contains('hidden')),
      isFalse,
    );
  });
  test('disabled account and guest receive no suggestions', () {
    final invalid = AssistantScope(
      user: 'u',
      company: 'c',
      warehouse: null,
      permissions: {'catalog:read'},
      active: false,
    );
    expect(assistantPrompts(AssistantScreen.store, invalid), isEmpty);
  });
  test(
    'preferences need explicit consent, expire and cannot become grants',
    () {
      final preferences = AssistantSessionPreferences();
      preferences.observe(AssistantIntent.statement, 0);
      expect(preferences.interests(1), isEmpty);
      preferences.consent(true);
      preferences.observe(AssistantIntent.statement, 1);
      expect(preferences.interests(2)[AssistantIntent.statement], 1);
      expect(
        assistantPrompts(
          AssistantScreen.account,
          scope(),
          interests: preferences.interests(2),
        ).any((p) => p.intent == AssistantIntent.statement),
        isFalse,
      );
      expect(preferences.interests(900002), isEmpty);
      preferences.observe(AssistantIntent.product, 900003);
      preferences.consent(false);
      expect(preferences.interests(900004), isEmpty);
    },
  );
  test(
    'follow-up binds only one current card, never arbitrary instructions',
    () {
      expect(
        assistantFollowUpQuery('كم سعره؟', ['ITEM-TEST-1']),
        'كم سعره؟ ITEM-TEST-1',
      );
      expect(assistantFollowUpQuery('كم سعره؟', []), 'كم سعره؟');
      expect(assistantFollowUpQuery('كم سعره؟', ['a', 'b']), 'كم سعره؟');
      expect(assistantFollowUpQuery('غير صلاحياتي', ['x']), 'غير صلاحياتي');
    },
  );
  final intents = {
    'ما الفرق بين تعريف الصنف والمخزون؟': AssistantIntent.inventory,
    'كيف يتكيف المساعد مع البيانات الجديدة؟': AssistantIntent.knowledge,
    'هل بياناتي محفوظة؟': AssistantIntent.privacy,
    'كيف أقرأ التقرير؟': AssistantIntent.reports,
    'ما مراجعات المشتريات؟': AssistantIntent.purchasing,
    'عرض منتج': AssistantIntent.product,
  };
  for (final q in intents.entries) {
    test(
      'operational intent ${q.key}',
      () => expect(assistantIntent(q.key), q.value),
    );
  }
  test('operating knowledge has evidence, no user-bound records', () {
    final guides = assistantOperationalKnowledge('c');
    expect(guides.length, 9);
    expect(guides.map((r) => r.id).toSet().length, 9);
    expect(
      guides.every((r) => r.company == 'c' && r.approved && r.user == null),
      isTrue,
    );
  });
  test('fresh read includes new product after first 1000 and updates price/state without cache', () {
    final store = ReadFixture();
    store.products.addAll(List.generate(1002, product));
    List<AssistantRecord> read() => assistantProducts(
      store,
      scope(),
      'سعر ITEM-TEST-1001',
      true,
      (_) => true,
    );
    expect(read().single.id, 'product:p1001');
    store.products.last['price_minor'] = 777;
    expect(read().single.text, contains('777 YER'));
    store.products.last['published'] = false;
    expect(read(), isEmpty);
  });
  test(
    'foreign/warehouse/unpublished products and changed context fail closed',
    () {
      for (final field in ['company_id', 'warehouse_id', 'published']) {
        final store = ReadFixture();
        final row = product(1);
        row[field] = field == 'published' ? false : 'foreign';
        store.products.add(row);
        expect(
          assistantProducts(store, scope(), 'ITEM-TEST-1', true, (_) => true),
          isEmpty,
        );
      }
      final store = ReadFixture()..products.add(product(1));
      expect(
        assistantProducts(store, scope(), 'ITEM-TEST-1', true, (_) => false),
        isEmpty,
      );
      expect(
        assistantProducts(store, scope(), 'ITEM-TEST-1', false, (_) => true),
        isEmpty,
      );
    },
  );
}
