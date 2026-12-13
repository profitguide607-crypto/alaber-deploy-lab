import '../../core/database/local_entity_store.dart';
import 'customer_registry_local.dart';

/// Contact is not an identity or an authentication factor. Autofill is limited
/// to records already owned by this device/account, never a global contact lookup.
class ContactIdentity {
  static String normalize(String value) {
    final trimmed = value.trim();
    return trimmed.contains('@')
        ? trimmed.toLowerCase()
        : CustomerRegistry.normalizePhone(trimmed);
  }

  static bool valid(String value) {
    final contact = value.trim();
    if (contact.contains('@')) {
      return contact.length <= 254 &&
          RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(contact);
    }
    return RegExp(r'^\+?[0-9 ()-]{7,32}$').hasMatch(contact) &&
        RegExp(r'^[0-9]{7,15}$').hasMatch(normalize(contact));
  }

  static List<Map<String, dynamic>> ownedMatches(
    LocalEntityStore store, {
    required String owner,
    required String company,
    required String contact,
  }) => store
      .list('customer')
      .where(
        (row) =>
            row['company_id'] == company &&
            row['owner_account_id'] == owner &&
            [row['phone'], row['email']].whereType<String>().any(
              (v) => v.isNotEmpty && normalize(v) == normalize(contact),
            ),
      )
      .toList();
}
