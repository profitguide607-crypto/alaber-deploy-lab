import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:app/core/authorization/access_registry.dart';
import 'package:app/core/authorization/visitor_identity.dart';
import 'package:app/core/authorization/permission_policy.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/features/accounting/default_chart_of_accounts.dart';
import 'package:app/features/accounting/local_sales_accounting.dart';
import 'package:app/features/cart/commerce_repository.dart';
import 'package:app/features/navigation/navigation_catalog.dart';
import 'package:app/features/orders/local_order_workflow.dart';
import 'package:app/features/payments/local_payment_service.dart';
import 'package:app/features/payments/payment_proofs_repository.dart';

class _Session extends SessionController {
  @override Future<SessionUser?> build() async => const SessionUser(id: 'owner', email: 'owner', isLocalAdmin: true, isLocalOnly: true);
  void replace(SessionUser value) => state = AsyncData(value);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late LocalDatabase db;
  late LocalEntityStore store;
  late ProviderContainer c;
  late LocalPaymentService payments;
  late CommerceRepository commerce;
  late String method;
  setUp(() async {
    db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory()); store = LocalEntityStore(db);
    for (final company in ['a','b']) {
      store.put(type:'company', id:company, payload:{'id':company,'local_only':true,'is_active':true});
      store.put(type:'warehouse', id:'w-$company', payload:{'id':'w-$company','company_id':company});
      seedDefaultChart(store, companyId:company);
    }
    store.put(type:'product',id:'p',payload:{'id':'p','company_id':'a','warehouse_id':'w-a','stock':10});
    store.put(type:'bank_account',id:'a:bank',payload:{'id':'bank','_company':'a','is_active':true,
      'ledger_account_id':DefaultChart.idFor('a',ChartRole.bank1),'bank_name':'اسم من الإدارة','account_last4':'1234'});
    c=ProviderContainer(overrides:[localDatabaseProvider.overrideWith((ref) async=>db),sessionProvider.overrideWith(_Session.new)]);
    await c.read(sessionProvider.future);
    c.read(selectedCompanyProvider.notifier).select('a');c.read(selectedWarehouseProvider.notifier).select('w-a');
    payments=c.read(localPaymentServiceProvider);commerce=c.read(commerceRepositoryProvider);
    await payments.createMethod('a',{'transferType':'bank_transfer','bankAccountId':'bank','currency':'YER','publicLabel':'طريقة منشورة','publicInstructions':'تعليمات من الإدارة'});
    method=(await payments.methods('a',admin:true)).single['id'] as String;
    (c.read(sessionProvider.notifier) as _Session).replace(VisitorIdentity(store).session());
    await commerce.addToCart(variantId:'p',quantity:2,companyId:'a',warehouseId:'w-a',productName:'صنف',priceMinor:1000,currency:'YER');
  });
  tearDown(() {c.dispose();db.close();});
  Future<Map<String,dynamic>> checkout({String? reference='REF-001',String? currency='YER',String? id}) => commerce.localCheckout(
    companyId:'a',warehouseId:'w-a',paymentMethod:'bank',paymentMethodId:id??method,paymentReference:reference,paymentCurrency:currency,
    customerName:'عميل',phone:'777123456',deliveryFeeMinor:500);
  void owner() => (c.read(sessionProvider.notifier) as _Session).replace(const SessionUser(id:'owner',email:'owner',isLocalAdmin:true,isLocalOnly:true));

  test('checkout stores order and pending proof atomically, never a payment or cloud operation',() async {
    final order=await checkout();final proof=store.list('payment_proof').single;
    expect(proof['status'],'pending');expect(proof['amount_minor'],2500);
    expect(order['payment_status'],'awaiting_review');expect(order['payment_currency'],'YER');
    expect(store.list('local_collection'),isEmpty);expect(store.list('local_sales_invoice'),isEmpty);
    expect(db.pendingSyncOperations().where((o)=>o.entityType=='order'),isEmpty);
    expect(await commerce.cart(),isEmpty);
  });
  test('only explicit admin review posts one receipt after approval; guest cannot review',() async {
    final order=await checkout();final proof=store.list('payment_proof').single;
    await expectLater(payments.review('a','${proof['id']}','accepted',null),throwsStateError);
    owner();await expectLater(payments.review('a','${proof['id']}','accepted',null),throwsStateError);
    await c.read(localOrderWorkflowProvider).transition('${order['id']}','approved');
    await payments.review('a','${proof['id']}','accepted',null);await payments.review('a','${proof['id']}','accepted',null);
    expect(store.list('local_collection').length,1);
    expect(LocalSalesAccounting(store).invoice('a','${order['id']}')!['balance_minor'],0);
    expect(store.list('audit_event').any((e)=>e['status']=='accepted'),isTrue);
  });
  test('invalid reference, foreign method and wrong currency keep cart and create no customer/order/proof',() async {
    for(final call in [()=>checkout(reference:''),()=>checkout(currency:'USD'),()=>checkout(id:'foreign')]) {
      await expectLater(call(),throwsStateError);
      expect(store.list('order'),isEmpty);expect(store.list('customer'),isEmpty);expect(store.list('payment_proof'),isEmpty);
      expect(await commerce.cart(),isNotEmpty);
    }
  });
  test('disabled destinations disappear publicly and cannot be submitted from stale selection',() async {
    final row=store.get('bank_account','a:bank')!;store.put(type:'bank_account',id:'a:bank',payload:{...row,'is_active':false});
    expect(await payments.methods('a'),isEmpty);await expectLater(checkout(),throwsStateError);
  });
  test('pending transfer locks order lines and prevents bypass by manual collection',() async {
    final order=await checkout();owner();final flow=c.read(localOrderWorkflowProvider);
    await expectLater(flow.editQuantity('${order['id']}',0,3),throwsStateError);
    await flow.transition('${order['id']}','approved');
    await expectLater(flow.collect(id:'${order['id']}',amount:2500,destinationType:'cash',destinationId:'',operationId:'manual'),throwsStateError);
    expect(store.list('local_collection'),isEmpty);
  });
  test('rejected proof unlocks pending order and rejected reference does not block a replacement',() async {
    final order=await checkout();owner();final proof=store.list('payment_proof').single;
    await payments.review('a','${proof['id']}','rejected','مرجع غير صحيح');
    await c.read(localOrderWorkflowProvider).editQuantity('${order['id']}',0,3);
    expect(store.list('order').single['total_minor'],3500);
  });
  test('public payment projection excludes ledger and private destination details',() async {
    final option=(await payments.methods('a')).single;
    expect(option.containsKey('ledger_account_id'),isFalse);expect(option.containsKey('destination_id'),isFalse);
    expect(option['public_label'],'طريقة منشورة');
  });
  test('proof queue reacts to a second checkout without manual refresh or a new screen',() async {
    final first = await checkout(reference:'FIRST'); owner();
    final queue = pendingPaymentProofsProvider('a');
    expect((await c.read(queue.future)).length,1);
    await c.read(localOrderWorkflowProvider).transition('${first['id']}','approved');
    final id=store.list('payment_proof').single['id'].toString();
    await payments.review('a',id,'accepted',null);
    expect(await c.read(queue.future),isEmpty);
    (c.read(sessionProvider.notifier) as _Session).replace(VisitorIdentity(store).session());
    await commerce.addToCart(variantId:'p',quantity:1,companyId:'a',warehouseId:'w-a',productName:'صنف',priceMinor:1000,currency:'YER');
    await checkout(reference:'SECOND'); owner();
    expect((await c.read(queue.future)).single.reference,'SECOND');
  });
  test('removing an allowed ledger currency hides and rejects stale payment method',() async {
    final key=DefaultChart.idFor('a',ChartRole.bank1);
    store.put(type:'ledger_account',id:key,payload:{...store.get('ledger_account',key)!, 'currencies':'USD','currency':'USD'});
    expect(await payments.methods('a'),isEmpty);
    await expectLater(checkout(),throwsStateError);
  });
  test('navigation has unique destinations and every screen permission is mapped or explicitly missing',() {
    expect(administrationDestinations.map((e)=>e.path).toSet().length,administrationDestinations.length);
    expect(screenCapabilityRoutes.keys.toSet(),registeredPermissions.where((p)=>p.startsWith('screen:')).toSet());
    expect(screenCapabilityRoutes['screen:commissions'],isEmpty);
    for(final item in administrationDestinations.where((e)=>e.path.startsWith('/admin/'))) {
      expect(PermissionPolicy.isRegisteredAdministrativeRoute(item.path),isTrue,reason:item.path);
    }
  });
}
