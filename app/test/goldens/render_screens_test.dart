import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/catalog/amazon/catalog_models.dart';
import 'package:app/features/catalog/amazon/catalog_editor_screen.dart';
import 'package:app/features/catalog/amazon/product_type_browser.dart';
import 'package:app/features/customers/customer_registration_screen.dart';
import 'package:app/features/shipping/shipment_tracking_screen.dart';
import 'package:app/features/shipping/shipping.dart';

const String kArabic = 'NotoSansArabic';

Future<void> _load(String family, List<String> paths) async {
  final FontLoader loader = FontLoader(family);
  bool any = false;
  for (final String p in paths) {
    final File f = File(p);
    if (f.existsSync()) {
      loader.addFont(Future<ByteData>.value(
          ByteData.view(f.readAsBytesSync().buffer)));
      any = true;
    }
  }
  if (any) await loader.load();
}

void main() {
  setUpAll(() async {
    await _load(kArabic, <String>[
      '/usr/share/fonts/truetype/noto/NotoSansArabic-Regular.ttf',
      '/usr/share/fonts/truetype/noto/NotoSansArabic-Bold.ttf',
    ]);
    await _load('MaterialIcons', <String>[
      '/home/user/sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    ]);
    await _load('Roboto', <String>[
      '/home/user/sdk/flutter/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf',
    ]);
  });

  Widget wrap(Widget child) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          fontFamily: kArabic,
          colorSchemeSeed: const Color(0xFF1B5E20),
        ),
        home: child,
      );

  testWidgets('catalog editor renders', (WidgetTester t) async {
    await t.binding.setSurfaceSize(const Size(430, 932));
    await t.pumpWidget(wrap(const CatalogEditorScreen(types: starterProductTypes)));
    await t.pumpAndSettle();
    expect(find.text('محرر الكتالوج'), findsOneWidget);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('catalog_editor.png'));
  });

  testWidgets('product type browser renders', (WidgetTester t) async {
    await t.binding.setSurfaceSize(const Size(430, 932));
    await t.pumpWidget(wrap(const ProductTypeBrowser(types: starterProductTypes)));
    await t.pumpAndSettle();
    expect(find.text('أنواع المنتجات'), findsOneWidget);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('type_browser.png'));
  });

  testWidgets('customer registration renders', (WidgetTester t) async {
    await t.binding.setSurfaceSize(const Size(430, 932));
    await t.pumpWidget(wrap(const CustomerRegistrationScreen()));
    await t.pumpAndSettle();
    expect(find.text('تسجيل عميل'), findsOneWidget);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('register.png'));
  });

  testWidgets('shipment tracking renders', (WidgetTester t) async {
    await t.binding.setSurfaceSize(const Size(430, 932));
    await t.pumpWidget(wrap(ShipmentTrackingScreen(
      methods: const <DeliveryMethod>[
        DeliveryMethod(id: 'm1', name: 'توصيل سريع داخل المدينة', feeMinor: 1500, minDays: 1, maxDays: 2),
        DeliveryMethod(id: 'm2', name: 'استلام من الفرع', kind: DeliveryKind.pickup),
      ],
      shipment: Shipment(id: 's1', orderId: 'o-1001', methodId: 'm1', feeMinor: 1500, trackingNo: 'TRK-1'),
    )));
    await t.pumpAndSettle();
    expect(find.text('الشحن والتوصيل'), findsOneWidget);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shipment.png'));
  });
}
