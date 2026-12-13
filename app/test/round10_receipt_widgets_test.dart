import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/cart/commerce_repository.dart';
import 'package:app/features/orders/customer_receipt_screen.dart';
import 'package:app/features/orders/order_tracking_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final name in ['NotoSansArabic', 'NotoSans']) {
      await (FontLoader(name)..addFont(rootBundle.load('assets/fonts/$name-Regular.ttf'))).load();
    }
  });
  for (final width in [390.0, 768.0, 1440.0]) {
    for (final dark in [false, true]) {
      for (final paid in [false, true]) {
        testWidgets('receipt at $width dark=$dark paid=$paid scales to 130% without overflow', (tester) async {
          tester.view.physicalSize = Size(width, 1100);tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);addTearDown(tester.view.resetViewInsets);
          final key=GlobalKey();
          final container=ProviderContainer(overrides:[
            orderDetailProvider('o').overrideWith((ref) async => {
              'id':'o','company_id':'c','order_number':'ORD-0001','status':'shipped',
              'total_minor':2200,'paid_minor':paid?2200:700,
              'balance_minor':paid?0:1500, 'payment_status':paid?'paid':'partially_paid',
            }),
          ]);
          await tester.pumpWidget(UncontrolledProviderScope(container:container,
            child:MaterialApp(theme:dark?AppTheme.dark:AppTheme.light, locale:const Locale('ar'),
              supportedLocales:const [Locale('ar')], localizationsDelegates:GlobalMaterialLocalizations.delegates,builder:(context,child)=>MediaQuery(
                data:MediaQuery.of(context).copyWith(textScaler:const TextScaler.linear(1.3)),
                child:Directionality(textDirection:TextDirection.rtl,child:child!)),
              home:RepaintBoundary(key:key,child:const CustomerReceiptScreen(orderId:'o')))));
          await tester.pumpAndSettle();
          expect(find.text(paid?'حالة الدفع: مدفوع':'حالة الدفع: آجل / رصيد مستحق'),findsOneWidget);
          expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,isNull);
          await tester.tap(find.byType(CheckboxListTile));await tester.pump();
          expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,isNotNull);
          if(!paid) {
            await tester.enterText(find.byType(TextField),'أتعهد بسداد الرصيد المتبقي');
            await tester.showKeyboard(find.byType(TextField));
            tester.view.viewInsets=const FakeViewPadding(bottom:320);await tester.pump();
            await tester.ensureVisible(find.text('تم الاستلام'));await tester.pump();
            expect(find.text('أتعهد بسداد الرصيد المتبقي'),findsOneWidget);
          }
          expect(tester.takeException(),isNull);
          final dir=Platform.environment['QUALITY_EVIDENCE_DIR'];
          if(dir!=null) {
            await tester.pumpAndSettle();
            await tester.runAsync(() async {
            final boundary=key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
            final image=await boundary.toImage(pixelRatio:1);
            final bytes=await image.toByteData(format:ui.ImageByteFormat.png);
            File('$dir/receipt-${width.toInt()}-${dark?'dark':'light'}-${paid?'paid':'credit'}.png')
              ..createSync(recursive:true)..writeAsBytesSync(bytes!.buffer.asUint8List());image.dispose();
            });
          }
          await tester.pumpWidget(const SizedBox.shrink());container.dispose();await tester.pump();
        });
      }
    }
  }
  testWidgets('tracking derives current step and links to separate receipt screen', (tester) async {
    final container=ProviderContainer(overrides:[orderDetailProvider('o').overrideWith((ref) async=>{
      'id':'o','status':'shipped','order_number':'ORD-1',
    })]);
    await tester.pumpWidget(UncontrolledProviderScope(container:container,child:const MaterialApp(home:OrderTrackingScreen(orderId:'o'))));
    await tester.pumpAndSettle();expect(find.text('الحالة الحالية'),findsOneWidget);
    await tester.tap(find.text('تأكيد الاستلام النهائي'));await tester.pumpAndSettle();
    expect(find.byType(CustomerReceiptScreen),findsOneWidget);
    expect(tester.takeException(),isNull);
    await tester.pumpWidget(const SizedBox.shrink());container.dispose();await tester.pump();
  });
}
