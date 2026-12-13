import 'payment_destination_profile.dart';

/// Read-only public display projection. Never changes receipt/invoice snapshots,
/// balances, account identifiers, payment status or accounting destinations.
abstract final class PaymentDestinationProjection {
  static Map<String, dynamic> display(
    Map<String, dynamic> method,
    Map<String, dynamic>? destination,
  ) {
    if (destination == null ||
        (destination['_company'] ?? destination['company_id']) !=
            method['company_id'] ||
        destination['id'] != method['destination_id']) {
      return const {};
    }
    return {
      'app_url': destination['appUrl'] ?? destination['app_url'] ?? '',
      'store_url': destination['storeUrl'] ?? destination['store_url'] ?? '',
      'icon_url': destination['iconUrl'] ?? destination['icon_url'] ?? '',
      'destination_name':
          destination['bank_name'] ?? destination['provider_name'] ?? '',
      'destination_last4': destination['account_last4'] ?? '',
      if (destination['customer_display'] is Map)
        ...PaymentDestinationProfile.fromJson(
          Map<String, dynamic>.from(destination['customer_display'] as Map),
        ).publicFields(
          legacyInstructions: '${method['public_instructions'] ?? ''}',
        ),
    };
  }
}
