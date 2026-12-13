import 'package:flutter/material.dart';

import '../../core/localization/app_strings.dart';
import 'commerce_repository.dart';

CustomerAddress? usableCheckoutAddress(
  List<CustomerAddress> addresses,
  String? id, {
  required bool online,
}) {
  final matches = addresses
      .where((a) => a.id == id && (!online || !a.isPending))
      .toList();
  return matches.length == 1 ? matches.single : null;
}

/// Same account-scoped address book used by AccountScreen and server checkout.
/// Selecting an address never selects a fee, invents a service area or posts.
class CheckoutSavedAddressPicker extends StatelessWidget {
  const CheckoutSavedAddressPicker({
    super.key,
    required this.addresses,
    required this.selected,
    required this.online,
    required this.enabled,
    required this.onSelected,
    this.onManageAddresses,
  });
  final List<CustomerAddress> addresses;
  final String? selected;
  final bool online, enabled;
  final VoidCallback? onManageAddresses;
  final ValueChanged<CustomerAddress?> onSelected;
  @override
  Widget build(BuildContext context) {
    final ar = context.strings.isArabic;
    final seen = <String>{};
    final unique = addresses.where((a) => seen.add(a.id)).toList();
    if (unique.isEmpty) {
      return Column(
        key: const ValueKey('checkout-no-saved-addresses'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            ar
                ? 'لا توجد عناوين محفوظة لهذه الشركة. أدخل عنوان التسليم أدناه أو أضفه من حسابي.'
                : 'No saved addresses for this company. Enter the delivery address below or add one in Account.',
          ),
          if (onManageAddresses != null)
            TextButton.icon(
              onPressed: enabled ? onManageAddresses : null,
              icon: const Icon(Icons.add_location_alt_outlined),
              label: Text(
                ar ? 'إدارة عناوين التسليم' : 'Manage delivery addresses',
              ),
            ),
        ],
      );
    }
    final value = usableCheckoutAddress(
      addresses,
      selected,
      online: online,
    )?.id;
    return DropdownButtonFormField<String>(
      key: ValueKey((
        value,
        Object.hashAll(addresses.map((a) => (a.id, a.isPending))),
      )),
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: ar ? 'عنوان من دفتر عناوينك' : 'Saved delivery address',
        hintText: ar ? 'اختر عنوانًا محفوظًا' : 'Choose a saved address',
        helperText: ar
            ? 'العناوين من حسابي؛ رسوم التوصيل من فئات الشحن المعتمدة.'
            : 'Addresses come from your account; fees come from approved shipping categories.',
      ),
      items: [
        for (final address in unique)
          DropdownMenuItem(
            value: address.id,
            enabled: !online || !address.isPending,
            child: Text(
              '${address.recipient} · ${address.city}${address.isPending ? (ar ? ' · بانتظار المزامنة' : ' · Sync pending') : ''}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: !enabled || unique.isEmpty
          ? null
          : (id) => onSelected(
              usableCheckoutAddress(addresses, id, online: online),
            ),
    );
  }
}
