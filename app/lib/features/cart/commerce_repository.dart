import 'local_address_book_view.dart';
import '../../core/networking/api_client.dart';
import '../shipping/delivery_categories.dart';
import '../shipping/delivery_service_area.dart';
import '../payments/payment_proof_input.dart';
import 'local_checkout_product_guard.dart';
import '../../core/sync/commerce_outbox_protocol.dart';
import '../../core/sync/sync_providers.dart';
import '../../core/sync/address_outbox_protocol.dart';
import '../payments/local_payment_service.dart';
import '../auth/auth_repository.dart';
import '../catalog/engine/catalog_stock.dart';
import '../../core/authorization/visitor_identity.dart';

import 'dart:async';

import '../accounting/local_sales_tax.dart';

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

export 'cart_calculations.dart' show cartSubtotalMinor;
import 'cart_calculations.dart';
import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/database/repository_write_scope.dart';
import '../customers/customer_registry_local.dart';
import '../customers/contact_identity.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';

part 'commerce_local_checkout.dart';
part 'commerce_addresses_orders.dart';
part 'commerce_address_commands.dart';
part 'commerce_scoped_operations.dart';
part 'commerce_repository_helpers.dart';
part 'commerce_checkout_remote.dart';
part 'commerce_checkout_quote.dart';
part 'commerce_cart_scope.dart';
part 'commerce_cart_commands.dart';
part 'commerce_cart_operations.dart';

class CustomerAddress {
  const CustomerAddress({
    required this.id,
    required this.recipient,
    required this.city,
    required this.addressLine,
    required this.phone,
    required this.countryCode,
    this.isPending = false,
  });
  final String id;
  final String recipient;
  final String city;
  final String addressLine;
  final String phone;
  final String countryCode;
  final bool isPending;
  factory CustomerAddress.fromJson(Map<String, dynamic> json) =>
      CustomerAddress(
        id: json['id'].toString(),
        isPending: json['local_pending'] == true,
        recipient: json['recipient'].toString(),
        city: json['city'].toString(),
        addressLine: (json['address_line'] ?? json['addressLine']).toString(),
        phone: json['phone'].toString(),
        countryCode: (json['country_code'] ?? json['countryCode']).toString(),
      );
}

class CommerceRepository {
  CommerceRepository(this._ref);
  final Ref _ref;
  bool get _usesLocalCommerce =>
      _ref.read(sessionProvider).asData?.value?.isLocalOnly == true;

  Future<List<Map<String, dynamic>>> cart() =>
      _cartWork(_cartImpl, write: false);

  Future<List<Map<String, dynamic>>> _cartImpl() async {
    await _checkVisitor('orders:read');
    final local = await _local;
    final scope = _scope(local);
    final cached = local.listScoped('cart_line', scope);
    if (_usesLocalCommerce) return cached;
    if (cached.isNotEmpty) {
      unawaited(
        _refreshCart(scope).catchError((_) => const <Map<String, dynamic>>[]),
      );
      return cached;
    }
    try {
      return await _refreshCart(scope);
    } on DioException catch (e) {
      if (!_offline(e)) rethrow;
      return const [];
    }
  }

  Future<List<Map<String, dynamic>>> _refreshCart(String scope) =>
      _cartWork(() => _loadCart(scope), write: false);
  Future<List<Map<String, dynamic>>> _loadCart(String scope) async {
    final response = await _ref.read(dioProvider).get<List<dynamic>>('/cart');
    if (response.data == null) {
      throw const FormatException('cart_response_missing');
    }
    final rows = _rows(response.data);
    _validateCartResponse(rows);
    final local = await _local;
    if (_scope(local) != scope) throw LocalWriteBlocked('cart_scope_changed');
    final actor = _accountId(local);
    final revision = response.headers.value('x-cart-revision');
    if (!local.database.commerceNeedsReview(actor)) {
      local.database.transaction(() {
        _cacheCartRows(local, scope, rows);
        if (CommerceOutboxProtocol.revision(revision)) {
          local.database.setSyncMetadata(
            CommerceOutboxProtocol.revisionKey(actor),
            revision!,
          );
        }
      });
    }

    return local.listScoped('cart_line', scope);
  }

  Future<Map<String, dynamic>> checkout({
    required String addressId,
    required String companyId,
    required String warehouseId,
    required String idempotencyKey,
    String? quoteCurrency,
    String? couponCode,
    List<Map<String, dynamic>>? expectedItems,
    Map<String, dynamic>? reviewedCloudQuote,
  }) {
    if (idempotencyKey.length < 16 || idempotencyKey.length > 128) {
      throw StateError('invalid_idempotency_key');
    }
    final reviewedQuote = reviewedCloudQuote == null
        ? null
        : Map<String, dynamic>.from(
            jsonDecode(jsonEncode(reviewedCloudQuote)) as Map,
          );
    final reviewed = expectedItems == null
        ? null
        : (jsonDecode(jsonEncode(expectedItems)) as List)
              .map((r) => Map<String, dynamic>.from(r as Map))
              .toList(growable: false);
    return _cartWork(
      () => _checkoutImpl(
        addressId: addressId,
        companyId: companyId,
        warehouseId: warehouseId,
        idempotencyKey: idempotencyKey,
        quoteCurrency: quoteCurrency,
        couponCode: couponCode,
        expectedItems: reviewed,
        reviewedCloudQuote: reviewedQuote,
      ),
      write: true,
      checkout: true,
      companyId: companyId,
      warehouseId: warehouseId,
    );
  }

  String newIdempotencyKey() {
    final entropy = List<int>.generate(
      24,
      (_) => Random.secure().nextInt(256),
    ).map((n) => n.toRadixString(16).padLeft(2, '0')).join();
    return 'order-$entropy';
  }
}

final commerceRepositoryProvider = Provider<CommerceRepository>(
  (ref) => CommerceRepository(ref),
);
final addressesProvider = FutureProvider<List<CustomerAddress>>((ref) {
  ref.watch(syncDataRevisionProvider);
  ref.watch(sessionProvider);
  ref.watch(selectedCompanyProvider);
  ref.watch(selectedWarehouseProvider);
  return ref.watch(commerceRepositoryProvider).addresses();
});
final cartProvider = FutureProvider<List<Map<String, dynamic>>>((ref) {
  ref.watch(sessionProvider);
  ref.watch(selectedCompanyProvider);
  ref.watch(selectedWarehouseProvider);
  ref.watch(syncDataRevisionProvider);
  return ref.watch(commerceRepositoryProvider).cart();
});
final ordersProvider = FutureProvider<List<Map<String, dynamic>>>((ref) {
  ref.watch(paymentDataRevisionProvider);
  ref.watch(syncDataRevisionProvider);
  ref.watch(sessionProvider);
  ref.watch(selectedCompanyProvider);
  ref.watch(selectedWarehouseProvider);
  return ref.watch(commerceRepositoryProvider).orders();
});
final orderDetailProvider = FutureProvider.family<Map<String, dynamic>, String>(
  (ref, id) {
    ref.watch(paymentDataRevisionProvider);
    ref.watch(syncDataRevisionProvider);
    ref.watch(sessionProvider);
    ref.watch(selectedCompanyProvider);
    ref.watch(selectedWarehouseProvider);
    return ref.watch(commerceRepositoryProvider).order(id);
  },
);
