part of 'commerce_repository.dart';

extension CommerceCartCommands on CommerceRepository {
  Future<void> _dispatchCommerce(String operationId) async {
    // Uses only the normal guarded engine/runtime. Does not enable disabled sync.
    await _ref.read(syncRuntimeProvider).runOperation(operationId);
  }

  void _requireSettledCommerce(
    LocalEntityStore local,
    String actor, {
    String? exceptOperation,
  }) {
    if (local.database.commerceNeedsReview(
      actor,
      exceptOperation: exceptOperation,
    )) {
      throw StateError('commerce_delivery_requires_review');
    }
  }

  Future<String> _cartRevisionForMutation(
    LocalEntityStore local,
    String scope,
    String actor,
  ) async {
    _requireSettledCommerce(local, actor);
    var revision = local.database.syncMetadata(
      CommerceOutboxProtocol.revisionKey(actor),
    );
    if (!CommerceOutboxProtocol.revision(revision)) {
      await _refreshCart(scope);
      revision = local.database.syncMetadata(
        CommerceOutboxProtocol.revisionKey(actor),
      );
    }
    if (!CommerceOutboxProtocol.revision(revision)) {
      throw StateError('cart_revision_refresh_required');
    }
    return revision!;
  }

  Future<void> _writeCart({
    required String variantId,
    required int quantity,
    required String companyId,
    required String warehouseId,
    bool deleting = false,
    String? productName,
    String? imageUrl,
    int? priceMinor,
    String? currency,
  }) async {
    _validateCartInput(
      variantId,
      deleting ? 1 : quantity,
      remote: !_usesLocalCommerce,
    );
    final local = await _local;
    final actor = _accountId(local);
    final scope = _scope(local, companyId: companyId, warehouseId: warehouseId);
    final previous = local.getScoped('cart_line', scope, variantId);
    if (deleting && previous == null) {
      throw StateError('cart_line_not_in_current_scope');
    }
    final product = local.get('product', variantId);
    final stock = product == null
        ? null
        : StockBook(local).sellableQuantity(
            companyId: companyId,
            warehouseId: warehouseId,
            productId: variantId,
          );
    final row = <String, dynamic>{
      ...?previous,
      'variantId': variantId,
      'variant_id': variantId,
      'companyId': companyId,
      'company_id': companyId,
      'warehouseId': warehouseId,
      'warehouse_id': warehouseId,
      'quantity': quantity,
      'owner_account_id': actor,
      'available': ?stock,
      'product_name': ?productName,
      'image_url': ?imageUrl,
      'unit_price_minor': ?priceMinor,
      'price_minor': ?priceMinor,
      'currency': ?currency,
    };
    if (_usesLocalCommerce) {
      if (!deleting) {
        LocalCheckoutProductGuard.validate(
          line: row,
          product: product,
          company: companyId,
          warehouse: warehouseId,
          currency: '${row['currency']}',
          available: stock ?? 0,
        );
      }
      if (local.database.commerceEntityUnsettled(
        'cart_line',
        _scopedId(scope, variantId),
      )) {
        throw StateError('legacy_local_cart_requires_review');
      }
      local.put(
        type: 'cart_line',
        id: variantId,
        scope: scope,
        payload: {...row, 'local_only': true, 'local_pending': false},
        deleted: deleting,
      );
      return;
    }
    final revision = await _cartRevisionForMutation(local, scope, actor);
    _requireSettledCommerce(local, actor);
    final command = CommerceOutboxProtocol.cartCommand(
      actor: actor,
      action: deleting ? 'delete' : 'set',
      company: companyId,
      warehouse: warehouseId,
      variant: variantId,
      quantity: deleting ? 0 : quantity,
      revision: revision,
    );
    final operationId = AddressOutboxProtocol.newId('cart-op');
    local.database.putAndQueueAtomic(
      entityType: 'cart_line',
      entityId: _scopedId(scope, variantId),
      payload: {
        ...?local.getScoped('cart_line', scope, variantId),
        ...row,
        'local_pending': true,
        '_commerce_command': command,
      },
      operationId: operationId,
      operation: deleting ? 'delete' : 'upsert',
      requestHash: CommerceOutboxProtocol.fingerprint(command),
      deleted: deleting,
      version:
          ((local.database.entityRecord(
                        'cart_line',
                        _scopedId(scope, variantId),
                      )?['version']
                      as num?)
                  ?.toInt() ??
              0) +
          1,
    );
    await _dispatchCommerce(operationId);
  }

  Future<void> _addToCartImpl({
    required String variantId,
    required int quantity,
    required String companyId,
    required String warehouseId,
    String? productName,
    String? imageUrl,
    int? priceMinor,
    String? currency,
  }) => _writeCart(
    variantId: variantId,
    quantity: quantity,
    companyId: companyId,
    warehouseId: warehouseId,
    productName: productName,
    imageUrl: imageUrl,
    priceMinor: priceMinor,
    currency: currency,
  );
  Future<void> _setQuantityImpl({
    required String variantId,
    required int quantity,
    required String companyId,
    required String warehouseId,
  }) => _writeCart(
    variantId: variantId,
    quantity: quantity,
    companyId: companyId,
    warehouseId: warehouseId,
  );
  Future<void> _removeImpl(String variantId) => _writeCart(
    variantId: variantId,
    quantity: 0,
    companyId: _ref.read(selectedCompanyProvider) ?? '',
    warehouseId: _ref.read(selectedWarehouseProvider) ?? '',
    deleting: true,
  );
}
