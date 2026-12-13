import 'package:flutter/material.dart';

import 'native_identity_import_service.dart';

/// Account-global identity review inside the EXISTING owner reconciliation
/// dialog. No verifier, internal ID, phone-ownership or permission claim shown.
class NativeIdentityReconcileDetails extends StatelessWidget {
  const NativeIdentityReconcileDetails({
    super.key,
    required this.review,
    required this.selected,
    required this.onChanged,
    this.preview,
  });
  final NativeIdentityImportReview review;
  final Set<int> selected;
  final void Function(int, bool)? onChanged;
  final NativeIdentityReconcileReview? preview;
  @override
  Widget build(BuildContext context) {
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    String t(String a, String b) => ar ? a : b;
    final users = review.identityUsers;
    final labels = {
      'loginIdentifier': t('اسم الدخول', 'Login identifier'),
      'loginPhone': t('هاتف الدخول', 'Login phone'),
      'contactEmail': t('بريد الاتصال', 'Contact email'),
      'contactPhone': t('هاتف الاتصال', 'Contact phone'),
      'displayName': t('الاسم', 'Display name'),
      'status': t('الحالة', 'Status'),
    };
    String value(dynamic raw) => switch (raw) {
      null => t('غير محدد', 'Not set'),
      'active' => t('نشط', 'Active'),
      'suspended' => t('موقوف', 'Suspended'),
      'pending' => t('بانتظار تغيير كلمة المرور', 'Password change required'),
      'closed' => t('مغلق', 'Closed'),
      _ => raw.toString(),
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          t(
            'تغييرات الهوية عامة للحساب في جميع الشركات، لا للشركة المحددة فقط. لا دمج للحسابات أو تغيير للمعرّفات أو منح صلاحيات. تغييرات الدخول أو الاعتماد أو الحالة تُبطل جلسات السيرفر السابقة؛ هاتف الاتصال ليس إثبات ملكية رقم.',
            'Identity changes affect the account across all companies, not just the selected company. No account merge, ID change or permission grant. Login, credential or status changes revoke prior server sessions; a contact phone is not proof of phone ownership.',
          ),
        ),
        SizedBox(
          width: 360,
          height: 180,
          child: ListView.builder(
            itemCount: users.length,
            itemBuilder: (context, index) => CheckboxListTile(
              key: ValueKey('native-identity-target-$index'),
              value: selected.contains(index),
              title: Text(users[index].name),
              subtitle: Text(users[index].login),
              onChanged: onChanged == null
                  ? null
                  : (checked) => onChanged!(index, checked == true),
            ),
          ),
        ),
        for (final delta in preview?.deltas ?? <Map<String, dynamic>>[])
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              [
                users.singleWhere((u) => u.id == delta['user_id']).name,
                for (final field in delta['fields'] as List)
                  '${labels[field['field']]}: ${value(field['before'])} → ${value(field['after'])}',
                if (delta['credential_changed'] == true)
                  t(
                    'سيُستبدل اعتماد كلمة المرور المحلي القائم، دون عرض قيمته.',
                    'The existing local password verifier will be replaced; its value is never displayed.',
                  ),
                '${t('الجلسات السابقة التي ستُبطل', 'Prior sessions to revoke')}: ${delta['sessions_to_revoke']}',
              ].join('\n'),
            ),
          ),
      ],
    );
  }
}
