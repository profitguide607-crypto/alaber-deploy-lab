part of 'commerce_repository.dart';

extension CommerceCartOperations on CommerceRepository {
  Future<void> addToCart({
    required String variantId,
    required int quantity,
    required String companyId,
    required String warehouseId,
    String? productName,
    String? imageUrl,
    int? priceMinor,
    String? currency,
  }) => _cartWork(
    () => _addToCartImpl(
      variantId: variantId,
      quantity: quantity,
      companyId: companyId,
      warehouseId: warehouseId,
      productName: productName,
      imageUrl: imageUrl,
      priceMinor: priceMinor,
      currency: currency,
    ),
    write: true,
    companyId: companyId,
    warehouseId: warehouseId,
  );
  Future<void> setQuantity({
    required String variantId,
    required int quantity,
    required String companyId,
    required String warehouseId,
  }) => _cartWork(
    () => _setQuantityImpl(
      variantId: variantId,
      quantity: quantity,
      companyId: companyId,
      warehouseId: warehouseId,
    ),
    write: true,
    companyId: companyId,
    warehouseId: warehouseId,
  );
  Future<void> remove(String variantId) =>
      _cartWork(() => _removeImpl(variantId), write: true);
  Future<Map<String, dynamic>> localCheckout({
    required String companyId,
    required String warehouseId,
    required String paymentMethod,
    required String customerName,
    required String phone,
    String addressLine = '',
    String? serviceArea,
    int deliveryFeeMinor = 0,
    String? deliveryTierId,
    String? deliveryLabel,
    bool deliveryPending = false,
    String? paymentMethodId,
    String? paymentReference,
    String paymentSenderAccount = '',
    String paymentAttachment = '',
    String? paymentCurrency,
    String? reviewedLocalTaxHash,
  }) => _cartWork(
    () => _localCheckoutImpl(
      companyId: companyId,
      warehouseId: warehouseId,
      paymentMethod: paymentMethod,
      customerName: customerName,
      phone: phone,
      addressLine: addressLine,
      serviceArea: serviceArea,
      deliveryFeeMinor: deliveryFeeMinor,
      deliveryTierId: deliveryTierId,
      deliveryLabel: deliveryLabel,
      deliveryPending: deliveryPending,
      paymentMethodId: paymentMethodId,
      paymentReference: paymentReference,
      paymentSenderAccount: paymentSenderAccount,
      paymentAttachment: paymentAttachment,
      paymentCurrency: paymentCurrency,
      reviewedLocalTaxHash: reviewedLocalTaxHash,
    ),
    write: true,
    checkout: true,
    companyId: companyId,
    warehouseId: warehouseId,
  );
}
