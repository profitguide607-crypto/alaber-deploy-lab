part of 'commerce_repository.dart';

extension CommerceCheckoutQuote on CommerceRepository {
  Future<Map<String, dynamic>> prepareCheckoutQuote({
    required String companyId,
    required String warehouseId,
    required DeliveryCategory category,
    String? couponCode,
  }) => _cartWork(
    () async {
      final local = await _local;
      final actor = _accountId(local);
      _requireSettledCommerce(local, actor);
      final scope = _scope(
        local,
        companyId: companyId,
        warehouseId: warehouseId,
      );
      final revision = await _cartRevisionForMutation(local, scope, actor);
      if (category.revision < 1) {
        throw StateError('server_delivery_category_required');
      }
      final result =
          (await _ref
                  .read(dioProvider)
                  .post<Map<String, dynamic>>(
                    '/checkout/quote',
                    data: {
                      'companyId': companyId,
                      'warehouseId': warehouseId,
                      'delivery': {
                        'id': category.id,
                        'revision': category.revision,
                      },
                      'couponCode': ?couponCode,
                    },
                    options: Options(followRedirects: false, maxRedirects: 0),
                  ))
              .data;
      if (result == null ||
          result['actorId'] != actor ||
          result['companyId'] != companyId ||
          result['warehouseId'] != warehouseId ||
          result['cartRevision'] != revision ||
          !CommerceOutboxProtocol.revision(result['quoteHash']) ||
          result['delivery'] is! Map) {
        throw const FormatException('checkout_quote_scope_mismatch');
      }
      final delivery = result['delivery'] as Map;
      if (delivery['id'] != category.id ||
          delivery['revision'] != category.revision ||
          delivery['feeMinor'] != category.feeMinor ||
          result['currency'] != category.currency ||
          delivery['label'] != category.nameAr) {
        throw StateError('delivery_quote_changed_review_required');
      }
      for (final key in [
        'subtotalMinor',
        'discountMinor',
        'netMinor',
        'taxMinor',
        'totalMinor',
      ]) {
        final value = result[key];
        if (value is! int || value < 0 || value > 9007199254740991) {
          throw const FormatException('checkout_quote_amount_invalid');
        }
      }
      if (result['netMinor'] + result['taxMinor'] != result['totalMinor']) {
        throw const FormatException('checkout_quote_totals_invalid');
      }
      return Map<String, dynamic>.from(result);
    },
    write: false,
    companyId: companyId,
    warehouseId: warehouseId,
  );
}
