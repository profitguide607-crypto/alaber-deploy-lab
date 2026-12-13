import 'package:flutter/material.dart';

import '../../core/localization/app_strings.dart';
import 'native_permission_plan.dart';

/// Human-readable, read-only consent detail. No credentials, protocol names,
/// internal role IDs or permission codes are rendered in this panel.
class NativePermissionReviewDetails extends StatelessWidget {
  const NativePermissionReviewDetails({
    super.key,
    required this.transfer,
    this.selected,
    this.onSelected,
    this.missing,
  });
  final NativePermissionTransfer transfer;
  final Set<int>? selected, missing;
  final void Function(int, bool)? onSelected;
  @override
  Widget build(BuildContext context) {
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    return SizedBox(
      width: double.maxFinite,
      height: 220,
      child: ListView.builder(
        itemCount: transfer.scopes.length,
        itemBuilder: (context, index) {
          final scope = transfer.scopes[index];
          final company = ar ? scope.companyAr : scope.companyEn;
          final state = !scope.active
              ? (ar ? 'موقوف' : 'Suspended')
              : scope.passwordChange
              ? (ar ? 'يتطلب تغيير كلمة المرور' : 'Password change required')
              : (ar ? 'نشط' : 'Active');
          return ExpansionTile(
            leading: selected == null
                ? null
                : Checkbox(
                    key: ValueKey('native-reconcile-target-$index'),
                    value: selected!.contains(index),
                    onChanged:
                        onSelected == null ||
                            !scope.active ||
                            scope.passwordChange
                        ? null
                        : (v) => onSelected!(index, v == true),
                  ),
            key: ValueKey('native-permission-scope-$index'),
            title: Text(
              '${scope.userName.isEmpty ? (ar ? 'حساب بلا اسم' : 'Unnamed account') : scope.userName} — $company',
            ),
            subtitle: Text(
              '$state · ${scope.permissions.length} ${ar ? 'صلاحية' : 'permissions'}${missing == null || selected?.contains(index) != true
                  ? ''
                  : missing!.contains(index)
                  ? (ar ? ' · ستعاد الرابطة' : ' · Binding will be restored')
                  : (ar ? ' · الرابطة قائمة' : ' · Binding already present')}',
            ),
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  scope.permissions.isEmpty
                      ? (ar ? 'بلا صلاحيات' : 'No permissions')
                      : scope.permissions
                            .map(context.strings.permissionLabel)
                            .join(ar ? '، ' : '; '),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
