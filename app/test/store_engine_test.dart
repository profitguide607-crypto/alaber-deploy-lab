import 'dart:io';
import 'dart:typed_data';

import 'package:sqlite3/sqlite3.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/features/catalog/engine/catalog_engine_models.dart';
import 'package:app/features/catalog/engine/catalog_image_files.dart';
import 'package:app/features/store_engine/payment_accounts.dart';
import 'package:app/features/store_engine/store_engine.dart';

CatalogEngineDraft _draft(String sku, {int sale = 15000, int cost = 9000, int stock = 10}) =>
    CatalogEngineDraft(
      sku: sku,
      nameAr: 'منتج $sku',
      nameEn: 'Product $sku',
      description: 'وصف كافٍ للاختبار المحاسبي ودورة البيع في محرك المتجر بالكامل.',
      companyId: 'cmp-alaber',
      warehouseId: 'wh-main',
      currency: 'YER',
      costPrice: cost,
      salePrice: sale,
      stockQty: stock,
      images: <CatalogEngineImage>[
        CatalogEngineImage(id: 'i1', reference: 'media:catalog_media/$sku.jpg', isPrimary: true),
      ],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LocalEntityStore store;
  late StoreEngine engine;

  setUp(() {
    final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    store = LocalEntityStore(db);
    engine = StoreEngine(store);
  });

  test('ملفات الصور: تُكتب على القرص كملفات ولا تُحفظ في القاعدة', () async {
    final dir = Directory.systemTemp.createTempSync('alaber_media_');
    final files = CatalogImageFileStore(root: dir);
    final bytes = Uint8List.fromList(List<int>.generate(2048, (int i) => i % 256));

    final ref = await files.store(productId: 'prd-1', bytes: bytes);
    // ignore: avoid_print
    print('MEDIA_REF=$ref EXISTS=${File('${dir.path}/catalog_media/${ref.split('/').last}').existsSync()}');
    expect(ref.startsWith('media:catalog_media/'), isTrue);
    expect(File('${dir.path}/catalog_media/${ref.split('/').last}').existsSync(), isTrue);

    final back = await files.read(ref);
    expect(back.length, 2048);
    expect(CatalogImageFileStore.isMediaReference(ref), isTrue);

    // لا شيء في القاعدة يحمل البايتات
    final r = engine.catalog.save(_draft('IMG-1'));
    expect(r.persisted, isTrue);
    final row = store.get('product', r.productId)!;
    final String serialized = row.toString();
    expect(serialized.contains('base64'), isFalse);

    expect(await files.delete(ref), isTrue);
    dir.deleteSync(recursive: true);
  });

  test('إيقاف وإظهار المنتج من المتجر', () {
    final r = engine.catalog.save(_draft('PUB-1'));
    expect(engine.catalog.isPublished(r.productId), isTrue);

    expect(engine.catalog.setPublished(r.productId, published: false), isTrue);
    expect(engine.catalog.isPublished(r.productId), isFalse);
    final storefront = engine.storefront(companyId: 'cmp-alaber', warehouseId: 'wh-main');
    // ignore: avoid_print
    print('STOREFRONT_AFTER_HIDE=${storefront.length}');
    expect(storefront, isEmpty, reason: 'المنتج الموقوف لا يظهر للعميل');

    engine.catalog.setPublished(r.productId, published: true);
    expect(engine.storefront(companyId: 'cmp-alaber', warehouseId: 'wh-main').length, 1);
  });

  test('دورة بيع كاملة: خصم مخزون + قيد + شرط تحصيل عند التسليم', () {
    final a = engine.catalog.save(_draft('S-1', sale: 15000, cost: 9000, stock: 10));
    final b = engine.catalog.save(_draft('S-2', sale: 5000, cost: 3000, stock: 5));

    final result = engine.checkout(
      orderId: 'ord-1',
      companyId: 'cmp-alaber',
      warehouseId: 'wh-main',
      lines: <Map<String, dynamic>>[
        <String, dynamic>{'product_id': a.productId, 'quantity': 2},
        <String, dynamic>{'product_id': b.productId, 'quantity': 1},
      ],
      shipping: 300,
      cashOnDelivery: true,
    );
    // ignore: avoid_print
    print('ORDER subtotal=${result['subtotal']} shipping=${result['shipping']} total=${result['total']} balanced=${result['balanced']}');
    expect(result['subtotal'], 35000);
    expect(result['total'], 35300);
    expect(result['balanced'], isTrue);

    final s = result['settlement'] as DeliverySettlement;
    expect(s.canHandover, isFalse, reason: 'دفع عند الاستلام بلا تحصيل = لا تسليم');
    expect(s.outstanding, 35300);

    // ignore: avoid_print
    print('SETTLEMENT=${s.reason}');
    expect(
      DeliverySettlement(invoiceTotal: 35300, collected: 35300, requiresCashOnDelivery: true).canHandover,
      isTrue,
    );

    // المخزون نزل فعلاً
    expect(
      engine.catalog.stock.availableQuantity(companyId: 'cmp-alaber', warehouseId: 'wh-main', productId: a.productId),
      8,
    );
    // القيود المتوازنة: تكلفة مبيعات = 2*9000 + 1*3000
    final tb = engine.catalog.stock.trialBalance(companyId: 'cmp-alaber');
    // ignore: avoid_print
    print('TB_AFTER_SALE=$tb');
    expect(tb['5110'], 21000);
    expect(engine.catalog.stock.journalTotalDebit, engine.catalog.stock.journalTotalCredit);
  });

  test('حساب العميل: تفضيلات + مفضلة + منتجاتي + إعادة الطلب', () {
    final a = engine.catalog.save(_draft('C-1'));
    engine.checkout(
      orderId: 'ord-c1',
      companyId: 'cmp-alaber',
      warehouseId: 'wh-main',
      lines: <Map<String, dynamic>>[
        <String, dynamic>{'product_id': a.productId, 'quantity': 3},
      ],
      shipping: 0,
      cashOnDelivery: false,
      customerId: 'cust-1',
      collected: 45000,
    );

    final updated = engine.customers.updateProfile('cust-1', name: 'شريف', phone: '+967777408477');
    expect(updated['name'], 'شريف');

    expect(engine.customers.toggleFavorite('cust-1', a.productId), isTrue);
    expect(engine.customers.favorites('cust-1'), contains(a.productId));
    expect(engine.customers.toggleFavorite('cust-1', a.productId), isFalse);
    expect(engine.customers.favorites('cust-1'), isEmpty);

    engine.customers.savePreference('cust-1', 'sort', 'newest');
    expect(engine.customers.profile('cust-1')['preferences']['sort'], 'newest');

    final purchased = engine.customers.purchasedProductIds('cust-1');
    // ignore: avoid_print
    print('PURCHASED=$purchased');
    expect(purchased, contains(a.productId));

    final lines = engine.customers.reorderByOrderId('ord-c1');
    // ignore: avoid_print
    print('REORDER=$lines');
    expect(lines.length, 1);
    expect(lines.first['product_id'], a.productId);
    expect(lines.first['quantity'], 3);
  });

  test('البنوك والمحافظ: بنك 1 ومحافظ 1-3 كسجلات قابلة للتعديل', () {
    ensurePaymentAccounts(store, companyId: 'cmp-alaber');
    ensurePaymentAccounts(store, companyId: 'cmp-alaber'); // idempotent
    final banks = store.list('bank_account');
    final wallets = store.list('wallet_account');
    // ignore: avoid_print
    print('BANKS=${banks.map((b) => '${b['name_ar']}/${b['code']}').toList()} WALLETS=${wallets.map((w) => '${w['name_ar']}/${w['code']}').toList()}');
    expect(banks.length, 1);
    expect(wallets.length, 3);
    expect(banks.first['name_ar'], 'بنك رقم 1');
    expect(wallets.map((w) => w['name_ar']), containsAll(<String>['محفظة رقم 1', 'محفظة رقم 2', 'محفظة رقم 3']));
  });

  test('تقارير المتجر: زيارات ومشاهدات وأفضل المنتجات والتحويل', () {
    final a = engine.catalog.save(_draft('R-1'));
    final b = engine.catalog.save(_draft('R-2'));
    engine.analytics.recordVisit(customerId: 'cust-1');
    engine.analytics.recordVisit(customerId: 'cust-2');
    engine.analytics.recordVisit();
    engine.analytics.recordProductView(a.productId);
    engine.analytics.recordProductView(a.productId);
    engine.analytics.recordProductView(b.productId);

    engine.checkout(
      orderId: 'ord-r1',
      companyId: 'cmp-alaber',
      warehouseId: 'wh-main',
      lines: <Map<String, dynamic>>[
        <String, dynamic>{'product_id': a.productId, 'quantity': 1},
      ],
      shipping: 0,
      cashOnDelivery: false,
      collected: 15000,
    );

    final report = engine.reports(companyId: 'cmp-alaber');
    // ignore: avoid_print
    print('REPORT=$report');
    expect(report['visitsTotal'], 3);
    expect(report['uniqueVisitors'], 2);
    expect(report['viewsTotal'], 3);
    expect(report['orders'], 1);
    expect(report['salesTotal'], 15000);
    expect(report['conversionBp'], 3333);
    expect((report['topViewed'] as Map)[a.productId], 2);
    expect((report['catalog'] as Map)['total'], 2);
  });

  test('عزل: بيع شركة لا يمسّ أرصدة شركة أخرى', () {
    final a = engine.catalog.save(_draft('ISO-1'));
    engine.checkout(
      orderId: 'ord-iso',
      companyId: 'cmp-alaber',
      warehouseId: 'wh-main',
      lines: <Map<String, dynamic>>[
        <String, dynamic>{'product_id': a.productId, 'quantity': 1},
      ],
      shipping: 0,
      cashOnDelivery: false,
      collected: 15000,
    );
    final other = engine.catalog.stock.trialBalance(companyId: 'cmp-novaclear');
    // ignore: avoid_print
    print('OTHER_TB=$other');
    expect(other, isEmpty);
    expect(engine.storefront(companyId: 'cmp-novaclear', warehouseId: 'wh-main'), isEmpty);
  });
}
