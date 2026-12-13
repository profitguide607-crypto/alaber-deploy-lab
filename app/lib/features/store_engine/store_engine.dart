import '../../core/database/local_entity_store.dart';
import '../catalog/engine/catalog_engine_repository.dart';
import '../catalog/engine/catalog_stock.dart';
import 'customer_profile_store.dart';
import 'payment_accounts.dart';
import 'store_analytics.dart';

/// محرك المتجر: وحدة قائمة بذاتها تعمل داخل التطبيق الآن، ومهيّأة لأن
/// تُستدعى من تطبيق ويب خفيف لاحقاً بلا إعادة كتابة — لا تعتمد على الواجهة.
class StoreEngine {
  StoreEngine(this.store)
      : catalog = CatalogEngineRepository(store),
        analytics = StoreAnalytics(store),
        customers = CustomerProfileStore(store);

  final LocalEntityStore store;
  final CatalogEngineRepository catalog;
  final StoreAnalytics analytics;
  final CustomerProfileStore customers;

  /// عرض المتجر: منتجات منشورة فقط، ومعها سبب عدم الإتاحة إن وُجد.
  List<Map<String, dynamic>> storefront({
    required String companyId,
    required String warehouseId,
    String? query,
  }) {
    return catalog
        .products(companyId: companyId, warehouseId: warehouseId, query: query)
        .where((dynamic d) => d.published)
        .map((dynamic d) => <String, dynamic>{
              'id': d.id,
              'name': d.nameAr,
              'price': d.salePrice,
              'currency': d.currency,
              'available': catalog.stock.availableQuantity(
                    companyId: companyId,
                    warehouseId: warehouseId,
                    productId: d.id!,
                  ) >
                  0,
              'image': d.images.isEmpty ? null : d.images.first.reference,
            })
        .toList(growable: false);
  }

  /// إتمام بيع: يخصم المخزون ويُرحّل قيد التكلفة، ويُرجع شرط التسليم.
  Map<String, dynamic> checkout({
    required String orderId,
    required String companyId,
    required String warehouseId,
    required List<Map<String, dynamic>> lines,
    required int shipping,
    required bool cashOnDelivery,
    String? customerId,
    int collected = 0,
    DateTime? at,
  }) {
    final DateTime when = at ?? DateTime.now();
    var subtotal = 0;
    var cost = 0;
    for (final Map<String, dynamic> line in lines) {
      final String productId = line['product_id'].toString();
      final int qty = (line['quantity'] as num).toInt();
      final dynamic draft = catalog.byId(productId);
      if (draft == null) throw StateError('منتج غير موجود: $productId');
      subtotal += (draft.salePrice as int) * qty;
      cost += (draft.costPrice as int) * qty;
      final bool ok = catalog.stock.post(
        StockMove(
          id: 'sale-$orderId-$productId',
          companyId: companyId,
          warehouseId: warehouseId,
          productId: productId,
          kind: StockMoveKind.sale,
          quantity: qty,
          unitCost: draft.costPrice,
          currency: draft.currency,
          at: when,
        ),
      );
      if (!ok) throw StateError('تعذّر ترحيل مخزون $productId');
    }
    final int total = subtotal + shipping;
    store.put(
      type: 'order',
      id: orderId,
      payload: <String, dynamic>{
        'id': orderId,
        'company_id': companyId,
        'warehouse_id': warehouseId,
        'customer_id': customerId ?? '',
        'items': lines,
        'subtotal': subtotal,
        'shipping': shipping,
        'total': total,
        'cost_total': cost,
        'collected': collected,
        'payment_kind': cashOnDelivery ? 'cod' : 'prepaid',
        'status': cashOnDelivery ? 'pending_delivery' : 'paid',
        'created_at': when.toIso8601String(),
      },
    );
    return <String, dynamic>{
      'order_id': orderId,
      'subtotal': subtotal,
      'shipping': shipping,
      'total': total,
      'cost_total': cost,
      'settlement': DeliverySettlement(
        invoiceTotal: total,
        collected: collected,
        requiresCashOnDelivery: cashOnDelivery,
      ),
      'balanced': catalog.stock.journalTotalDebit == catalog.stock.journalTotalCredit,
    };
  }


  /// جسر السلة: يكتب سطر `cart_line` في نفس نطاق السلة الذي يقرأه
  /// `CommerceRepository` (نفس النوع ونفس المفاتيح)، فيظهر المنتج في السلة
  /// فوراً بلا شبكة. سعر الوحدة يُحفظ كما في الكتالوج بلا مقابل عملة.
  Map<String, dynamic>? addToCart({
    required String scope,
    required String productId,
    required String companyId,
    required String warehouseId,
    int quantity = 1,
  }) {
    final dynamic draft = catalog.byId(productId);
    if (draft == null) return null;
    final int available = catalog.stock.availableQuantity(
      companyId: companyId,
      warehouseId: warehouseId,
      productId: productId,
    );
    if (available < quantity) return null;
    final Map<String, dynamic> row = <String, dynamic>{
      'id': productId,
      'variant_id': productId,
      'product_id': productId,
      'name': draft.nameAr,
      'name_ar': draft.nameAr,
      'quantity': quantity,
      'qty': quantity,
      'price_minor': draft.salePrice,
      'unit_price': draft.salePrice,
      'currency': draft.currency,
      'company_id': companyId,
      'warehouse_id': warehouseId,
      'image_url': draft.images.isEmpty ? null : draft.images.first.reference,
      'local_pending': true,
    };
    store.put(type: 'cart_line', id: productId, scope: scope, payload: row);
    return row;
  }

  /// سطور السلة الحالية من نفس النطاق — ما تعرضه شاشة السلة.
  List<Map<String, dynamic>> cartLines(String scope) =>
      store.listScoped('cart_line', scope);

  int cartTotal(String scope) => cartLines(scope).fold(
        0,
        (int sum, Map<String, dynamic> row) =>
            sum + (((row['unit_price'] ?? row['price_minor']) as num?)?.toInt() ?? 0) *
                (((row['quantity'] ?? row['qty']) as num?)?.toInt() ?? 0),
      );
  Map<String, dynamic> reports({required String companyId}) {
    final List<Map<String, dynamic>> orders = store
        .list('order')
        .where((Map<String, dynamic> o) => (o['company_id'] ?? companyId) == companyId)
        .toList(growable: false);
    final int sales = orders.fold(0, (int s, Map<String, dynamic> o) => s + ((o['total'] as num?)?.toInt() ?? 0));
    final int customers = store.list('customer_profile').length;
    return <String, dynamic>{
      ...analytics.report(orders: orders.length, salesTotal: sales, customers: customers),
      'catalog': catalog.dashboard(companyId: companyId),
    };
  }
}
