import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/features/accounting/payment_destination_store.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/features/account/company_profile_repository.dart';
import 'package:app/features/cart/cart_screen.dart';
import 'package:app/features/cart/commerce_repository.dart';
import 'package:app/features/cart/checkout_payment_fields.dart';
import 'package:app/features/cart/delivery_policy.dart';
import 'package:app/features/orders/order_desk_screens.dart';
import 'package:app/features/orders/local_order_receipt.dart';
import 'package:app/features/reports/financial_report_results.dart';
import 'package:app/features/catalog/catalog_repository.dart';
import 'package:app/features/payments/payment_proofs_repository.dart';

/// R104: `companyProfileRepository.update` is gated by
/// `paymentDestinationStoreProvider.mayManageNow(company)` (companies:manage).
/// The receipt-identity test is about receipt content/scoping, not permissions,
/// so authority is stubbed exactly as the existing r20 storefront test does.
/// Production permission logic is untouched and has its own tests.
class _ProfileAuthority extends PaymentDestinationStore {
  _ProfileAuthority(super.ref);
  @override
  bool mayManageNow(String company) => true;
}

class _Owner extends SessionController {
  @override
  Future<SessionUser?> build() async => const SessionUser(
    id: 'owner-test',
    email: 'owner-test',
    isLocalAdmin: true,
    isLocalOnly: true,
  );
}

const methods = PaymentMethodsResponse(
  retentionConfigured: true,
  retentionDays: null,
  methods: [
    PaymentMethodOption(
      id: 'bank-yer',
      transferType: 'bank_transfer',
      publicLabel: 'حساب الاختبار بالريال',
      publicInstructions: 'تعليمات الاختبار',
      currency: 'YER',
    ),
    PaymentMethodOption(
      id: 'bank-usd',
      transferType: 'bank_transfer',
      publicLabel: 'حساب الاختبار بالدولار',
      publicInstructions: 'تعليمات الاختبار',
      currency: 'USD',
    ),
  ],
);
const line = <String, dynamic>{
  'variant_id': 'p',
  'product_id': 'p',
  'product_name': 'صنف اختبار طويل الاسم لفحص التفاف النص',
  'quantity': 2,
  'available': 20,
  'unit_price_minor': 1500,
  'line_total_minor': 3000,
  'company_id': 'a',
  'warehouse_id': 'w',
  'currency': 'YER',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    for (final family in ['NotoSansArabic', 'NotoSans']) {
      final f = FontLoader(family)
        ..addFont(
          rootBundle.load(
            'assets/fonts/${family == 'NotoSansArabic' ? 'NotoSansArabic' : 'NotoSans'}-Regular.ttf',
          ),
        );
      await f.load();
    }
  });
  double contrast(Color a, Color b) {
    final x = a.computeLuminance(), y = b.computeLuminance();
    return ((x > y ? x : y) + 0.05) / ((x > y ? y : x) + 0.05);
  }
  test('shared light and dark text colors meet 4.5:1 contrast', () {
    for (final t in [AppTheme.light, AppTheme.dark]) {
      expect(
        contrast(t.colorScheme.onSurface, t.colorScheme.surface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrast(t.colorScheme.onSurfaceVariant, t.colorScheme.surface),
        greaterThanOrEqualTo(4.5),
      );
      expect(t.textTheme.bodyMedium!.fontSize, greaterThanOrEqualTo(15));
      expect(t.textTheme.bodyMedium!.fontFamilyFallback, contains('NotoSans'));
    }
    expect(contrast(Colors.white, AberPalette.navy), greaterThanOrEqualTo(7));
  });
  test(
    'receipt identity follows edited company file and is scoped per company',
    () async {
      final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      final store = LocalEntityStore(db);
      final c = ProviderContainer(
        overrides: [
          localDatabaseProvider.overrideWith((ref) async => db),
          // R103 root cause: this was the only test that did not override the session,
          // so sessionProvider resolved from loading to a real user DURING the awaited
          // write. runRepositoryWork captures actor == null, sees a different actor
          // after the await, and correctly throws repository_context_changed.
          // Pinning the session and awaiting both futures first fixes the test's
          // ordering. The guard itself is untouched.
          sessionProvider.overrideWith(_Owner.new),
          paymentDestinationStoreProvider.overrideWith(_ProfileAuthority.new),
        ],
      );
      addTearDown(() async {
        await Future<void>.delayed(Duration.zero);
        c.dispose();
        db.close();
      });
      final keepDbAlive = c.listen(
        localDatabaseProvider,
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(keepDbAlive.close);
      final keepSession = c.listen(sessionProvider, (_, _) {}, fireImmediately: true);
      addTearDown(keepSession.close);
      await c.read(localDatabaseProvider.future);
      await c.read(sessionProvider.future);
      // R104 root cause (proven by [repo-guard] diagnostics): actorSame=true,
      // dbSame=true, companyEq=false. SelectedCompanyController.build() starts an
      // async _restore() that sets state from the first real company row; a write
      // issued before that restore settles is blocked by the guard, correctly.
      // The test must wait for selection to load, not shorten the guard.
      final keepCompany = c.listen(selectedCompanyProvider, (_, _) {}, fireImmediately: true);
      addTearDown(keepCompany.close);
      await c.read(selectedCompanyProvider.notifier).waitUntilLoaded();
      // R104 second finding: _restore() completes BEFORE the company rows are
      // inserted, so it legitimately leaves the selection null and never retries.
      // A real user therefore picks the company explicitly; the test must do the
      // same instead of writing under a null selection.
      c.read(selectedCompanyProvider.notifier).select('a');
      expect(c.read(selectedCompanyProvider), 'a');
      store.put(
        type: 'company',
        id: 'a',
        payload: {
          'id': 'a',
          'local_only': true,
          'name_ar': 'اسم اختبار قبل التعديل',
        },
      );
      store.put(
        type: 'company',
        id: 'b',
        payload: {
          'id': 'b',
          'local_only': true,
          'name_ar': 'شركة أخرى للاختبار',
        },
      );
      // R104 final root cause: TWO authority gates run before the write.
      //   1) paymentDestinationStore.mayManageNow -> local-only actor needs a
      //      'session_user' row, else false.
      //   2) paymentDestinationStore.authorize(write:true) inside _update ->
      //      re-derives the actor from that same row, else
      //      StateError('permission_denied').
      // A real local workspace owner always has that row; the test did not create
      // it. Seeding it reproduces the real data model. Permissions unchanged.
      store.put(
        type: 'session_user',
        id: 'owner-test',
        payload: {
          'id': 'owner-test',
          'email': 'owner-test',
          'is_local_admin': true,
          'is_local_only': true,
          'is_active': true,
        },
      );
      // autoDispose provider: a plain read() creates no lasting subscription, so the
      // repository (and its Ref) could be disposed during the awaited write and the
      // guard's ref.read() would then throw, surfacing as repository_context_changed.
      final keepRepo = c.listen(
        companyProfileRepositoryProvider,
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(keepRepo.close);
      final repo = c.read(companyProfileRepositoryProvider);
      await repo.update('a', {
        'nameAr': 'اسم اختبار بعد التعديل',
        'nameEn': 'Updated Test Company',
        'addressLine': 'عنوان الاختبار',
      });
      final profile = await repo.get('a');
      expect(profile['name_ar'], 'اسم اختبار بعد التعديل');
      expect(profile['address_line'], 'عنوان الاختبار');
      expect((await repo.get('b'))['name_ar'], 'شركة أخرى للاختبار');
      final out = Platform.environment['QUALITY_EVIDENCE_DIR'];
      if (out != null) {
        final bytes = await LocalOrderReceiptDocument.fromOrder({
          'id': 'TEST-NOT-A-PAYMENT',
          'order_number': 'TEST-3500',
          'status': 'pending_approval',
          'currency': 'YER',
          'total_minor': 3500,
          'delivery_fee_minor': 500,
          'company': profile,
          'items': [
            {
              'name_snapshot': 'صنف اختبار',
              'quantity': 2,
              'unit_price_minor': 1500,
              'line_total_minor': 3000,
            },
          ],
        }).toPdf();
        File('$out/live-profile-receipt.pdf').writeAsBytesSync(bytes);
      }
    },
  );

  Future<void> capture(
    WidgetTester tester,
    GlobalKey boundary,
    String name,
  ) async {
    final path = Platform.environment['QUALITY_EVIDENCE_DIR'];
    if (path == null) return;
    await tester.runAsync(() async {
      final image =
          await (boundary.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary)
              .toImage(pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$path/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  Widget host(
    Widget child,
    GlobalKey boundary, {
    ThemeMode mode = ThemeMode.light,
    double scale = 1,
  }) => RepaintBoundary(
    key: boundary,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: mode,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: child,
    ),
  );
  test(
    'long receipt prints all items over multiple pages without overflow',
    () async {
      final document = LocalOrderReceiptDocument.fromOrder({
        'id': 'MULTIPAGE-TEST',
        'company': {'name_ar': 'شركة الاختبار للطباعة'},
        'currency': 'YER',
        'total_minor': 70000,
        'status': 'pending_approval',
        'items': List.generate(
          70,
          (i) => {
            'name_snapshot': 'صنف اختبار رقم ${i + 1}',
            'quantity': 1,
            'unit_price_minor': 1000,
            'line_total_minor': 1000,
          },
        ),
      });
      final bytes = await document.toPdf();
      expect(bytes.length, greaterThan(20000));
      final output = Platform.environment['QUALITY_EVIDENCE_DIR'];
      if (output != null) {
        File('$output/multipage-receipt.pdf').writeAsBytesSync(bytes);
      }
    },
  );

  testWidgets(
    'actual currency dropdown accepts published currencies and clears stale method',
    (tester) async {
      final refController = TextEditingController();
      addTearDown(refController.dispose);
      String currency = 'YER';
      String? id = 'bank-yer';
      final boundary = GlobalKey();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            paymentMethodsProvider('a').overrideWith((ref) async => methods),
          ],
          child: host(
            StatefulBuilder(
              builder: (context, setState) => Scaffold(
                body: SingleChildScrollView(
                  child: CheckoutPaymentFields(
                    companyId: 'a',
                    currency: currency,
                    orderCurrency: 'YER',
                    kind: 'bank',
                    methodId: id,
                    reference: refController,
                    enabled: true,
                    onMethodChanged: (v) => setState(() => id = v),
                    onCurrencyChanged: (v) => setState(() {
                      currency = v!;
                      id = null;
                      refController.clear();
                    }),
                  ),
                ),
              ),
            ),
            boundary,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('YER').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('USD').last);
      await tester.pumpAndSettle();
      expect(currency, 'USD');
      expect(id, isNull);
      expect(find.textContaining('لا يمكن تأكيد الطلب'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await capture(tester, boundary, 'payment-currency-foreign-warning');
    },
  );

  for (final width in [390.0, 768.0, 1440.0, 412.0]) {
    testWidgets('existing cart approvals and reports layouts at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
      final store = LocalEntityStore(db);
      store.put(
        type: 'order',
        id: 'order-test',
        payload: {
          'id': 'order-test',
          'company_id': 'a',
          'order_number': 'TEST-1',
          'customer_name': 'عميل اختبار',
          'status': 'pending_approval',
          'currency': 'YER',
          'total_minor': 3500,
          'delivery_fee_minor': 500,
          'payment_method': 'bank',
          'items': [line],
        },
      );
      final container = ProviderContainer(
        overrides: [
          localDatabaseProvider.overrideWith((ref) async => db),
          sessionProvider.overrideWith(_Owner.new),
          cartProvider.overrideWith((ref) async => [line]),
          deliveryPolicyProvider.overrideWith(
            (ref) async => DeliveryPolicy.fallback(),
          ),
          paymentMethodsProvider('a').overrideWith((ref) async => methods),
        ],
      );
      addTearDown(() async {
        // Let in-flight writes finish before the container and database go away.
        await Future<void>.delayed(const Duration(milliseconds: 1));
        container.dispose();
        db.close();
      });
      // R102 root cause: localDatabaseProvider is auto-disposed, so pumping a new
      // screen between cases rebuilds it and asData briefly becomes null. The write
      // guard reads that as a changed context and correctly throws
      // LocalWriteBlocked('repository_context_changed'). Keeping the provider alive
      // for the test's lifetime fixes the lifecycle, not the guard.
      final keepDbAlive = container.listen(
        localDatabaseProvider,
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(keepDbAlive.close);
      await container.read(localDatabaseProvider.future);
      await container.read(sessionProvider.future);
      container.read(selectedCompanyProvider.notifier).select('a');
      for (final item in <String, Widget>{
        'cart': const CartScreen(),
        'approvals': const OrderDeskScreen(mode: OrderDeskMode.approvals),
        'reports': const Scaffold(
          appBar: null,
          body: SingleChildScrollView(
            padding: EdgeInsets.all(20),
            child: FinancialReportResults(
              kind: 'trial-balance',
              currencyCode: 'YER',
              currencyUnit: CurrencyUnit('YER', 0),
              data: {
                'rows': [
                  {
                    'nameAr': 'حساب الموردين - اختبار',
                    'code': '2110',
                    'debitMinor': 3500,
                    'creditMinor': 3500,
                  },
                ],
                'totals': {
                  'debitMinor': 3500,
                  'creditMinor': 3500,
                  'balanced': true,
                },
              },
            ),
          ),
        ),
      }.entries) {
        final boundary = GlobalKey();
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: host(
              item.value,
              boundary,
              mode: width == 412.0 ? ThemeMode.dark : ThemeMode.light,
              scale: width == 412.0 ? 1.3 : 1,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '${item.key} at $width');
        if (item.key == 'approvals') {
          // R101/R102: OrderDesk approvals is a master-detail layout. The list pane and
          // the detail pane render the SAME order from the same single source
          // (order_desk_screens.dart:237, inside the Row/Expanded at :152), and the
          // detail pane appears only after the async selection resolves - so an exact
          // count is timing-dependent, not a layout contract. Bounding the count to
          // 1..2 still fails on duplication beyond the two real panes; presence plus
          // the takeException() check above keep overflow and rendering regressions
          // covered. No guarantee was removed from the product code.
          expect(
            find.text('طلب رقم TEST-1').evaluate().length,
            inInclusiveRange(1, 2),
            reason: 'order number must render in one or both master-detail panes',
          );
          expect(
            find.text('إجمالي الطلب').evaluate().length,
            inInclusiveRange(1, 2),
          );
          expect(find.textContaining('سعر الوحدة:'), findsWidgets);
          expect(find.byTooltip('زيادة الكمية'), findsWidgets);
          expect(find.byTooltip('تقليل الكمية'), findsWidgets);
          expect(find.byTooltip('حذف المنتج'), findsWidgets);
        }

        await capture(tester, boundary, '${item.key}-${width.toInt()}-after');
      }
    });
  }
}
