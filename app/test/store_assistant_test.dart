import 'package:sqlite3/sqlite3.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/core/authorization/permission_policy.dart';
import 'package:app/features/catalog/engine/catalog_engine_models.dart';
import 'package:app/features/store_engine/store_assistant.dart';
import 'package:app/features/store_engine/store_engine.dart';

CatalogEngineDraft _draft(String sku) => CatalogEngineDraft(
      sku: sku,
      nameAr: 'كوكيتل الشعر',
      nameEn: 'Hair Cocktail',
      description: 'وصف كافٍ لاختبار المساعد الذكي وردّه على استفسار السعر والتوفّر.',
      companyId: 'cmp-alaber',
      warehouseId: 'wh-main',
      currency: 'YER',
      costPrice: 9000,
      salePrice: 15000,
      stockQty: 5,
      images: const <CatalogEngineImage>[
        CatalogEngineImage(id: 'i1', reference: 'media:catalog_media/a1.jpg', isPrimary: true),
      ],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LocalEntityStore store;
  late StoreEngine engine;
  late StoreAssistant assistant;

  setUp(() {
    final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    store = LocalEntityStore(db);
    engine = StoreEngine(store);
    assistant = StoreAssistant(engine);
  });

  test('المساعد يجيب من البيانات المحلية للسعر والتوفّر', () {
    engine.catalog.save(_draft('A-1'));
    final r = assistant.reply(
      'كم سعر كوكيتل الشعر؟',
      companyId: 'cmp-alaber',
      warehouseId: 'wh-main',
    );
    // ignore: avoid_print
    print('ASSISTANT_ANSWER=${r.text} TOPIC=${r.topic}');
    expect(r.topic, 'product');
    expect(r.text.contains('15000'), isTrue);
    expect(r.text.contains('متوفر'), isTrue);
    expect(r.handoff, isFalse);
  });

  test('سؤال خارج المعرفة يُحوَّل لموظف بدل اختلاق جواب', () {
    final r = assistant.reply('هل لديكم فرع في عدن؟',
        companyId: 'cmp-alaber', warehouseId: 'wh-main');
    // ignore: avoid_print
    print('HANDOFF=${r.handoff} TEXT=${r.text}');
    expect(r.handoff, isTrue);
  });

  test('بلا قناة خارجية: لا ادّعاء إرسال', () async {
    expect(assistant.outboundConfigured, isFalse);
    expect(await assistant.deliver('+967777408477', 'مرحباً'), isNull);
  });

  test('بعد ضبط قناة: الإرسال يُمرَّر فعلاً', () async {
    final sent = <String>[];
    final wired = StoreAssistant(engine, sendOutbound: (String to, String body) async {
      sent.add('$to|$body');
      return 'wamid.TEST';
    });
    final id = await wired.deliver('+967777408477', 'مرحباً بك');
    // ignore: avoid_print
    print('OUTBOUND=$sent ID=$id');
    expect(id, 'wamid.TEST');
    expect(sent.length, 1);
  });

  test('عزل الصلاحيات: مسارات الإدارة مرفوضة بلا مستخدم (fail-closed)', () {
    for (final String path in <String>[
      '/admin/users',
      '/admin/companies',
      '/admin/local-data',
      '/admin/reports',
      '/admin/store-reports',
    ]) {
      final bool allowed = PermissionPolicy.route(null, path);
      // ignore: avoid_print
      print('ROUTE $path → allowed=$allowed');
      expect(allowed, isFalse, reason: 'لا وصول لمسار إداري بلا مستخدم مصرّح');
    }
  });

  test('عزل بيانات: منتج/طلب شركة لا يظهر لشركة أخرى', () {
    final a = engine.catalog.save(_draft('ISO-2'));
    engine.checkout(
      orderId: 'ord-iso-2',
      companyId: 'cmp-alaber',
      warehouseId: 'wh-main',
      lines: <Map<String, dynamic>>[
        <String, dynamic>{'product_id': a.productId, 'quantity': 1},
      ],
      shipping: 0,
      cashOnDelivery: false,
      collected: 15000,
    );
    expect(engine.storefront(companyId: 'cmp-novaclear', warehouseId: 'wh-main'), isEmpty);
    final other = engine.reports(companyId: 'cmp-novaclear');
    // ignore: avoid_print
    print('OTHER_REPORT orders=${other['orders']} sales=${other['salesTotal']}');
    expect(other['orders'], 0);
    expect(other['salesTotal'], 0);
  });
}
