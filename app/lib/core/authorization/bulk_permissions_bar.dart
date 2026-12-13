import 'package:flutter/material.dart';

import 'bulk_permissions.dart';

/// شريط «تفعيل الكل / تعطيل الكل» لشاشة الصلاحيات.
/// لا يحتفظ بحالة: يأخذ القائمة الحالية ويُرجع المجموعة الجديدة للمستدعي،
/// فيبقى مصدر الحقيقة واحداً ولا تُنسخ الصلاحيات في الواجهة.
class BulkPermissionsBar extends StatelessWidget {
  const BulkPermissionsBar({
    super.key,
    required this.allPermissions,
    required this.current,
    required this.onChanged,
    this.enabled = true,
  });

  final List<String> allPermissions;
  final List<String> current;
  final ValueChanged<Set<String>> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final bool allOn = allPermissionsEnabled(allPermissions, current);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: <Widget>[
          OutlinedButton.icon(
            onPressed: !enabled
                ? null
                : () => onChanged(
                      bulkSetPermissions(allPermissions, current, enable: true),
                    ),
            icon: const Icon(Icons.done_all, size: 18),
            label: const Text('تفعيل الكل'),
          ),
          const SizedBox(width: 8),
          OutlinedButton.icon(
            onPressed: !enabled
                ? null
                : () => onChanged(
                      bulkSetPermissions(allPermissions, current, enable: false),
                    ),
            icon: const Icon(Icons.remove_done, size: 18),
            label: const Text('تعطيل الكل'),
          ),
          const Spacer(),
          Text(
            permissionsProgress(allPermissions, current),
            style: Theme.of(context).textTheme.labelMedium,
          ),
          if (allOn) ...<Widget>[
            const SizedBox(width: 6),
            const Icon(Icons.verified_outlined, size: 16),
          ],
        ],
      ),
    );
  }
}
