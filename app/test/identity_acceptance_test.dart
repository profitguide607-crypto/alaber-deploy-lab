import 'package:app/features/orders/customer_receipt_service.dart';
import 'package:app/features/orders/order_routing.dart';
import 'package:app/features/orders/order_desk_screens.dart';
import 'package:app/features/accounting/bank_accounts_repository.dart';
import 'package:app/features/accounting/wallet_accounts_repository.dart';
import 'package:app/features/payments/admin_payment_methods_repository.dart';
import 'package:app/features/payments/payment_proofs_repository.dart';
import 'package:app/features/reports/local_financial_reports.dart';
import 'package:app/features/accounting/local_sales_accounting.dart';
import 'package:app/features/accounting/default_chart_of_accounts.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:app/core/authorization/access_registry.dart';
import 'package:app/core/authorization/permission_policy.dart';
import 'package:app/core/authorization/visitor_identity.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/core/local_offline/local_offline_seed.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_storage.dart';
import 'package:app/core/session/local_auth_service.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/account/local_user_admin_repository.dart';
import 'package:app/features/account/permissions_users_panel.dart';
import 'package:app/features/cart/cart_screen.dart';
import 'package:app/features/cart/delivery_policy.dart';
import 'package:app/features/cart/commerce_repository.dart';
import 'package:app/features/orders/local_order_workflow.dart';
import 'package:app/features/notifications/notifications_repository.dart';

class _Storage implements SessionStorage, LocalCredentialStorage {
  final credentials = <String, String>{};
  SessionTokens? tokens;
  @override Future<void> clear() async { tokens = null; }
  @override Future<String?> readLocalCredential(String id) async => credentials[id.toLowerCase()];
  @override Future<void> writeLocalCredential(String id, String encoded) async { credentials[id.toLowerCase()] = encoded; }
  @override Future<SessionTokens?> read() async => tokens;
  @override Future<void> write(SessionTokens value, {bool? persist}) async { tokens = value; }
}
class _Offline extends NetworkSettingsController {
  @override NetworkSettings build() => const NetworkSettings.defaults();
  @override Future<void> waitUntilLoaded() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late LocalDatabase db;
  late LocalEntityStore store;
  late ProviderContainer container;
  setUp(() async {
    db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    store = LocalEntityStore(db);
    for (final id in ['a', 'b']) {
      store.put(type: 'company', id: id, payload: {'id': id, 'name_ar': id, 'local_only': true, 'is_active': true});
      store.put(type: 'warehouse', id: 'wh-$id', payload: {'id': 'wh-$id', 'company_id': id, 'is_active': true});
    }
    seedDefaultChart(store, companyId: 'a');
    seedDefaultChart(store, companyId: 'b');
    store.put(type: 'product', id: 'product-a', payload: {'id': 'product-a', 'company_id': 'a', 'warehouse_id': 'wh-a', 'stock': 20});
    final storage = _Storage();
    container = ProviderContainer(overrides: [
      localDatabaseProvider.overrideWith((ref) async => db),
      networkSettingsProvider.overrideWith(_Offline.new),
      sessionStorageProvider.overrideWithValue(storage),
      localAuthServiceProvider.overrideWithValue(LocalAuthService(storage)),
    ]);
    await container.read(sessionProvider.future);
    container.read(selectedCompanyProvider.notifier).select('a');
    container.read(selectedWarehouseProvider.notifier).select('wh-a');
  });
  tearDown(() { container.dispose(); db.close(); });

  Future<void> admin() async {
    await container.read(sessionProvider.notifier).signIn(defaultAdminIdentifier, defaultAdminPassword, allowOnline: false);
  }
  Future<void> guest() => container.read(sessionProvider.notifier).enterGuest();
  Future<void> add({int quantity = 1}) => container.read(commerceRepositoryProvider).addToCart(
    variantId: 'product-a', quantity: quantity, companyId: 'a', warehouseId: 'wh-a',
    productName: 'منتج اختبار', priceMinor: 1000, currency: 'YER');
  Future<Map<String, dynamic>> checkout() => container.read(commerceRepositoryProvider).localCheckout(
    companyId: 'a', warehouseId: 'wh-a', paymentMethod: 'cod',
    customerName: 'اختبار', phone: '777123456', deliveryFeeMinor: 500);

  test('root gets every current permission on first login and newly created companies', () async {
    await admin();
    final root = container.read(sessionProvider).requireValue!;
    expect(root.isWorkspaceOwner, isTrue);
    for (final id in ['a','b']) {
      for (final permission in registeredPermissions) {
        expect(root.hasPermissionFor(id, permission), isTrue, reason: '$id $permission');
        expect(root.companyRoles[id]!.permissions, contains(permission));
      }
    }
    expect(root.hasPermissionFor('future-company', 'future:feature'), isTrue);
    expect(PermissionPolicy.screen(root, '/cart', companyId: 'b'), isTrue);
    expect(PermissionPolicy.route(root, '/admin/order-approvals', companyId: 'b', availableCompanyIds: ['a','b']), isTrue);
    expect(PermissionPolicy.route(root, '/admin/misspelled-feature', companyId: 'a'), isFalse);
  });

  test('CI guard reports every admin screen missing its authorization mapping', () {
    final source = File('lib/app/app.dart').readAsStringSync() +
        File('lib/app/app_routes_part.dart').readAsStringSync();
    final paths = RegExp("path: '(/admin/[^']+)'?").allMatches(source).map((m) => m[1]!);
    expect(paths, isNotEmpty);
    for (final path in paths) {
      expect(PermissionPolicy.isRegisteredAdministrativeRoute(path), isTrue,
        reason: 'New admin route $path must be mapped to an explicit permission before merging');
    }
    for (final role in staffRoleTemplates.values) {
      expect(role.every(registeredPermissions.contains), isTrue);
    }
  });

  test('CI guard reports literal feature permissions absent from the registry', () {
    final pattern = RegExp(r"'((?:screen|catalog|companies|users|orders|inventory|purchasing|reports|accounting|payments|customers|marketplace|commissions):[a-z:-]+)'");
    for (final entity in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!entity.path.endsWith('.dart') || entity.path.contains('/localization/')) continue;
      for (final match in pattern.allMatches(entity.readAsStringSync())) {
        expect(registeredPermissions, contains(match[1]),
          reason: 'Register ${match[1]} used by ${entity.path} before merging');
      }
    }
  });

  test('visitor is a visible role but not a password-bearing user or customer record', () async {
    final usersBefore = store.list('session_user').length;
    await guest();
    final visitor = container.read(sessionProvider).requireValue!;
    expect(visitor.isGuest, isTrue);
    expect(visitor.isLocalAdmin, isFalse);
    expect(visitor.hasPermissionFor('a', 'orders:write'), isFalse);
    expect(visitor.hasPermissionFor('a', 'orders:create'), isTrue);
    expect(visitor.id, db.visitorPrincipalId());
    expect(visitor.id, isNot('guest:${db.deviceId()}')); // Fresh DB identity is no longer a device alias.
    expect(store.list('session_user').length, usersBefore);
    expect(store.list('customer'), isEmpty);
    await expectLater(container.read(commerceRepositoryProvider).changeOrderStatus('not-an-order', 'approved'), throwsStateError);
    expect(PermissionPolicy.screen(visitor, '/cart', companyId: 'a'), isTrue);
    expect(PermissionPolicy.screen(visitor, '/catalog-editor', companyId: 'a'), isFalse);
    expect(PermissionPolicy.route(visitor, '/admin/users', companyId: 'a'), isFalse);
    expect(PermissionPolicy.screen(visitor, '/register', companyId: 'a'), isFalse);
    await add();
    expect((await container.read(commerceRepositoryProvider).cart()).single['quantity'], 1);
    container.invalidate(sessionProvider);
    expect((await container.read(sessionProvider.future))!.id, visitor.id);
    expect((await container.read(commerceRepositoryProvider).cart()).single['quantity'], 1);
  });

  test('admin can see and edit visitor policy without granting it any admin privileges', () async {
    await admin();
    final repo = container.read(localUserAdminRepositoryProvider);
    final users = await repo.listForCompany('a');
    expect(users.any((u) => u['id'] == guestPolicyId), isTrue);
    await repo.update(companyId: 'a', userId: guestPolicyId,
      permissions: guestPermissionCeiling.where((p) => p != 'screen:cart').toList());
    expect(store.list('audit_event'), isNotEmpty);
    await expectLater(repo.update(companyId: 'a', userId: guestPolicyId,
      permissions: ['companies:manage']), throwsStateError);
    await guest();
    final visitor = container.read(sessionProvider).requireValue!;
    expect(PermissionPolicy.screen(visitor, '/cart', companyId: 'a'), isFalse);
    expect(PermissionPolicy.screen(visitor, '/cart', companyId: 'b'), isTrue);
    await expectLater(add(), throwsStateError);
    await expectLater(repo.create(companyId: 'a', email: 'intruder@test.com', displayName: 'intruder',
      password: 'Password123', permissions: ['companies:manage']), throwsStateError);
  });

  test('root assigns named staff roles with overrides and staff cannot create more users', () async {
    await admin();
    final repository = container.read(localUserAdminRepositoryProvider);
    final permissions = [...staffRoleTemplates['مراجع']!, 'catalog:read']..remove('reports:read');
    final staff = await repository.create(companyId: 'a', email: 'reviewer@example.test',
        displayName: 'مراجع', password: 'StrongPassword123',
        permissions: permissions, roleLabel: 'مراجع');
    final scope = (staff['companyRoles'] as List).single as Map;
    expect(scope['role_label'], 'مراجع');
    expect(scope['permissions'], contains('catalog:read'));
    expect(scope['permissions'], isNot(contains('reports:read')));
    await container.read(sessionProvider.notifier).signIn('reviewer@example.test', 'StrongPassword123', allowOnline: false);
    final user = container.read(sessionProvider).requireValue!;
    expect(user.hasPermissionFor('a', 'accounting:read'), isTrue);
    expect(user.hasPermissionFor('b', 'accounting:read'), isFalse);
    expect(PermissionPolicy.route(user, '/admin/users', companyId: 'a'), isFalse);
    await expectLater(repository.create(companyId: 'a', email: 'other@example.test',
        displayName: 'غير مسموح', password: 'StrongPassword123'), throwsStateError);
  });

  test('same shared role on two devices still produces different principals', () {
    final other = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(other.close);
    final otherStore = LocalEntityStore(other);
    otherStore.put(type: 'company', id: 'a', payload: {'id':'a'});
    expect(VisitorIdentity(store).session().id, isNot(VisitorIdentity(otherStore).session().id));
  });

  test('guest and root carts stay separate and selecting a company never leaks rows', () async {
    await guest();
    await add(quantity: 2);
    final repo = container.read(commerceRepositoryProvider);
    expect((await repo.cart()).single['quantity'], 2);
    container.read(selectedCompanyProvider.notifier).select('b');
    container.read(selectedWarehouseProvider.notifier).select('wh-b');
    expect(await repo.cart(), isEmpty);
    await admin();
    container.read(selectedCompanyProvider.notifier).select('a');
    container.read(selectedWarehouseProvider.notifier).select('wh-a');
    expect(await repo.cart(), isEmpty);
    await guest();
    expect((await repo.cart()).single['quantity'], 2);
  });

  test('guest purchase registers a cash customer then root approves and delivers the SAME order', () async {
    await guest();
    await add(quantity: 2);
    final repo = container.read(commerceRepositoryProvider);
    final order = await checkout();
    expect(order['total_minor'], 2500);
    expect(order['status'], 'pending_approval');
    expect(store.list('customer').single['kind'], 'cash');
    expect(await repo.cart(), isEmpty);
    await expectLater(container.read(localOrderWorkflowProvider).transition(order['id'], 'approved'), throwsStateError);
    await admin();
    final workflow = container.read(localOrderWorkflowProvider);
    for (final status in ['approved','preparing','shipped']) {
      expect((await workflow.transition(order['id'], status))['status'], status);
    }
    expect(store.list('order').length, 1, reason: 'No unscoped approval clone');
    await guest();
    final receiptOrder = OrderRouting.resolve(store, 'a', order['id']);
    CustomerReceiptService(store).confirm(company: 'a', orderId: order['id'],
      scope: LocalEntityStore.scopeOfId(receiptOrder.entityId)!,
      actor: container.read(sessionProvider).requireValue!, mode: 'credit', undertaking: 'أتعهد بسداد الرصيد');
    expect((await repo.orders()).single['status'], 'delivered');
    final notices = await container.read(notificationsRepositoryProvider).list('a');
    expect(notices.length, 4);
    await container.read(notificationsRepositoryProvider).markRead('a', notices.first.id);
    expect((await container.read(notificationsRepositoryProvider).list('a')).length, 4);
  });

  test('root purchase itself follows the existing single order flow locally', () async {
    await admin();
    await add(quantity: 3);
    final order = await checkout();
    expect(order['total_minor'], 3500);
    for (final status in ['approved','preparing','shipped']) {
      await container.read(localOrderWorkflowProvider).transition(order['id'], status);
    }
    final receiptOrder = OrderRouting.resolve(store, 'a', order['id']);
    CustomerReceiptService(store).confirm(company: 'a', orderId: order['id'],
      scope: LocalEntityStore.scopeOfId(receiptOrder.entityId)!,
      actor: container.read(sessionProvider).requireValue!, mode: 'credit', undertaking: 'أتعهد بسداد الرصيد');
    expect((await container.read(commerceRepositoryProvider).orders()).single['status'], 'delivered');
  });

  testWidgets('390px cart: plus, minus and delete change the real repository totals', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(() async {
      await admin(); await add();
      await container.read(cartProvider.future);
      await container.read(deliveryPolicyProvider.future);
    });
    await tester.pumpWidget(UncontrolledProviderScope(container: container,
      child: MaterialApp(locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const CartScreen())));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await tester.pumpAndSettle(const Duration(milliseconds: 50), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
    expect(find.text('9 إلى 10 أرقام، ويُمنع تكراره'), findsNothing);
    await tester.tap(find.byIcon(Icons.add));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await tester.pumpAndSettle(const Duration(milliseconds: 50), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 3));
    final doubled = await tester.runAsync(() => container.read(commerceRepositoryProvider).cart());
    expect(doubled!.single['quantity'], 2);
    await tester.runAsync(() => container.read(cartProvider.future));
    await tester.pumpAndSettle();
    expect(find.text('2,000 YER'), findsWidgets);
    await tester.tap(find.byIcon(Icons.remove));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await tester.pumpAndSettle(const Duration(milliseconds: 50), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 3));
    final reduced = await tester.runAsync(() => container.read(commerceRepositoryProvider).cart());
    expect(reduced!.single['quantity'], 1);
    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await tester.pumpAndSettle(const Duration(milliseconds: 50), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 3));
    expect(await tester.runAsync(() => container.read(commerceRepositoryProvider).cart()), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('legacy admin order desk real taps approve, prepare, ship and deliver without cloning the order', (tester) async {
    late Map<String, dynamic> order;
    await tester.runAsync(() async {
      await admin(); await add(quantity: 2); order = await checkout();
      // Legacy policy remains valid; new receipt-policy behavior is tested above.
      final saved = OrderRouting.resolve(store, 'a', order['id']);
      final legacy = {...saved.row}..remove('recognition_policy');
      store.put(type: 'order', id: saved.entityId, payload: legacy);
    });
    await tester.pumpWidget(UncontrolledProviderScope(container: container,
      child: MaterialApp(locale: const Locale('ar'), supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const OrderDeskScreen(mode: OrderDeskMode.management))));
    await tester.pumpAndSettle();
    for (final step in {
      'اعتماد الطلب':'approved', 'بدء التجهيز':'preparing',
      'شحن الطلب':'shipped', 'تأكيد التسليم':'delivered',
    }.entries) {
      final button = find.text(step.key);
      expect(button, findsOneWidget);
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      expect(button.hitTestable(), findsOneWidget);
      await tester.tap(button); await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
      await tester.pumpAndSettle();
      expect(store.list('order').single['status'], step.value);
      expect(store.list('order').single['id'], order['id']);
    }
    expect(store.list('audit_event').length, 4);
    expect(tester.takeException(), isNull);
  });

  testWidgets('permissions UI: root switches all on/locked and guest has no account-creation button', (tester) async {
    await tester.runAsync(admin);
    final root = container.read(sessionProvider).requireValue!;
    final users = (await tester.runAsync(() => container.read(localUserAdminRepositoryProvider).listForCompany('a')))!;
    Widget panel(String category) => MaterialApp(
      locale: const Locale('ar'), supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Scaffold(body: SingleChildScrollView(child: PermissionsUsersPanel(
        session: root, companyId: 'a', companyName: 'a', readOnly: false, busy: false,
        userCategory: category, usersFuture: Future.value(users), selectedUserId: null,
        onUserChanged: (_) {}, onAdd: () {}, onEdit: (_) {},
        onPermissionChanged: (_,_,_) {}, onActiveChanged: (_,_) {}, onRetry: () {},
      ))));
    await tester.pumpWidget(panel('administration')); await tester.pumpAndSettle();
    expect(find.text('المدير الرئيسي'), findsWidgets);
    final switches = tester.widgetList<Switch>(find.byType(Switch)).toList();
    expect(switches, isNotEmpty);
    expect(switches.every((s) => s.value && s.onChanged == null), isTrue);
    await tester.pumpWidget(panel('visitors')); await tester.pumpAndSettle();
    expect(find.text('عميل زائر'), findsWidgets);
    expect(find.byIcon(Icons.person_add_alt_1), findsNothing);
    expect(tester.takeException(), isNull);
  });
  Future<String> bank({bool wallet=false}) async {
    final input = {'code':'test-account','nameAr':'حساب تجريبي','nameEn':'Test',
      'accountLast4':'1234','currency':'YER',
      'ledgerAccountId':DefaultChart.idFor('a',wallet?ChartRole.wallet1:ChartRole.bank1),
      if(wallet)'providerName':'جهة اختبار محفظة',if(!wallet)'bankName':'جهة اختبار بنك'};
    return wallet ? (await container.read(walletAccountsRepositoryProvider).create('a',input)).id :
      (await container.read(bankAccountsRepositoryProvider).create('a',input)).id;
  }
  test('v21 bank and wallet creation require a real company ledger, not user account numbers', () async {
    await admin();
    await expectLater(container.read(bankAccountsRepositoryProvider).create('a',{
      'code':'bad','nameAr':'اختبار','accountLast4':'1234'}),throwsStateError);
    final first=await bank(); final wallet=await bank(wallet:true);
    expect((await container.read(bankAccountsRepositoryProvider).list('a')).single.id,first);
    expect((await container.read(walletAccountsRepositoryProvider).list('a')).single.id,wallet);
    expect(await container.read(bankAccountsRepositoryProvider).list('b'),isEmpty);
    await guest();
    await expectLater(bank(),throwsStateError);
  });
  test('v21 pending order steppers update totals and become immutable on approval', () async {
    await guest();await add(quantity:2);final order=await checkout();await admin();
    final workflow=container.read(localOrderWorkflowProvider);
    await workflow.editQuantity('${order['id']}',0,3);
    final fresh=store.list('order').singleWhere((r)=>r['id']==order['id']);
    expect(fresh['total_minor'],3500);
    await workflow.transition('${order['id']}','approved');
    await expectLater(workflow.editQuantity('${order['id']}',0,4),throwsStateError);
  });
  test('v21 bank transfer proof is manually accepted once; statements equal open balance', () async {
    await admin();final destination=await bank();
    await container.read(adminPaymentMethodsRepositoryProvider).create('a',{
      'transferType':'bank_transfer','bankAccountId':destination,'publicLabel':'تحويل تجريبي',
      'publicInstructions':'مرجع التحويل','currency':'YER'});
    final method=(await container.read(adminPaymentMethodsRepositoryProvider).list('a')).single;
    await guest();await add(quantity:2);final order=await checkout();
    await admin();await container.read(localOrderWorkflowProvider).transition('${order['id']}','approved');
    await guest();
    final proofs=container.read(paymentProofsRepositoryProvider);
    final options=await proofs.methods('a');expect(options.methods.single.id,method.id);
    final proof=await proofs.submit(companyId:'a',invoiceId:'${order['id']}',methodId:method.id,reference:'bank-test-ref');
    expect(proof.status,'pending');
    await expectLater(proofs.review(companyId:'a',proofId:proof.id,decision:'accepted'),throwsStateError);
    await admin();
    await proofs.review(companyId:'a',proofId:proof.id,decision:'accepted');
    await proofs.review(companyId:'a',proofId:proof.id,decision:'accepted');
    expect(store.list('local_collection').length,1);
    final invoice=LocalSalesAccounting(store).invoice('a','${order['id']}')!;
    expect(invoice['balance_minor'],0);
    final now=DateTime.now().toUtc();final from=DateTime.utc(now.year,1,1).toIso8601String().substring(0,10);
    final to=DateTime.utc(now.year,12,31).toIso8601String().substring(0,10);
    final reports=container.read(localFinancialReportsProvider);
    final statement=await reports.statement('a','${order['customer_id']}',from,to);
    expect(statement['closingBalanceMinor'],invoice['balance_minor']);
    final trial=await reports.report(kind:'trial-balance',companies:['a'],currency:'YER',from:from,to:to,asOf:to);
    expect((trial['totals'] as Map)['balanced'],isTrue);
    final balance=await reports.report(kind:'balance-sheet',companies:['a'],currency:'YER',from:from,to:to,asOf:to);
    expect((balance['totals'] as Map)['balanced'],isTrue);
    expect(store.list('notification').where((n)=>n['type']=='payment_review').length,1);
    await guest();await expectLater(reports.statement('a','${order['customer_id']}',from,to),throwsStateError);
  });

}
