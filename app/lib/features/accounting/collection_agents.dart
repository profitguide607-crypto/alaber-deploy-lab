import '../../core/database/local_entity_store.dart';

/// حسابات المحصلين والموصلين — أدوار مستقرة تُزرع مرة واحدة فقط.
///
/// القاعدة الملزمة: البذر idempotent. يُفحص الكود ثم الدور قبل الإنشاء،
/// فلا تتكرر الحسابات عند إعادة التشغيل، ولا يُستبدل اسم عدّله المستخدم.
abstract final class AgentAccounts {
  static const String collectorParent = '1180';
  static const String driverParent = '1190';
  static const List<String> collectorRoles = <String>[
    'collector_1',
    'collector_2',
    'collector_3',
  ];
  static const List<String> driverRoles = <String>[
    'driver_1',
    'driver_2',
    'driver_3',
    'driver_4',
  ];

  static String collectorCode(int index) => '${1180 + index}';
  static String driverCode(int index) => '${1190 + index}';

  static bool isAgentRole(String role) =>
      collectorRoles.contains(role) || driverRoles.contains(role);

  /// يعيد عدد الحسابات المُنشأة حديثاً (صفر عند التكرار).
  static int seed(LocalEntityStore store, String companyId) {
    int created = 0;
    created += _group(
      store,
      companyId,
      collectorParent,
      'المحصلون',
      'Collectors',
    );
    created += _group(store, companyId, driverParent, 'الموصلون', 'Drivers');
    for (int i = 1; i <= collectorRoles.length; i++) {
      created += _leaf(
        store,
        companyId,
        code: collectorCode(i),
        parent: collectorParent,
        role: collectorRoles[i - 1],
        nameAr: 'محصل رقم $i',
        nameEn: 'Collector $i',
      );
    }
    for (int i = 1; i <= driverRoles.length; i++) {
      created += _leaf(
        store,
        companyId,
        code: driverCode(i),
        parent: driverParent,
        role: driverRoles[i - 1],
        nameAr: 'موصل رقم $i',
        nameEn: 'Driver $i',
      );
    }
    return created;
  }

  static List<Map<String, dynamic>> accounts(
    LocalEntityStore store,
    String companyId,
    String rolePrefix,
  ) {
    final rows = store
        .list('ledger_account')
        .where(
          (r) =>
              (r['_company'] ?? r['company_id']) == companyId &&
              '${r['role'] ?? ''}'.startsWith(rolePrefix) &&
              (r['is_active'] == 1 || r['is_active'] == true) &&
              (r['is_posting'] == 1 || r['is_posting'] == true) &&
              r['account_type'] == 'asset',
        )
        .toList();
    rows.sort((a, b) => '${a['code']}'.compareTo('${b['code']}'));
    return rows;
  }

  static int _group(
    LocalEntityStore store,
    String companyId,
    String code,
    String nameAr,
    String nameEn,
  ) {
    if (_exists(store, companyId, code, nameAr, nameEn)) return 0;
    store.put(
      type: 'ledger_account',
      id: '$companyId:$code',
      payload: <String, dynamic>{
        'id': '$companyId:$code',
        'code': code,
        'name_ar': nameAr,
        'name_en': nameEn,
        'account_type': 'asset',
        'normal_balance': 'debit',
        'is_posting': 0,
        'parent_account_id': '$companyId:1100',
        'currency': _currency(store, companyId),
        'currencies': _currency(store, companyId),
        'fx_rate': 1,
        'role': '',
        'is_system': 1,
        'is_active': 1,
        '_company': companyId,
        'source': 'agent_seed',
      },
    );
    return 1;
  }

  static int _leaf(
    LocalEntityStore store,
    String companyId, {
    required String code,
    required String parent,
    required String role,
    required String nameAr,
    required String nameEn,
  }) {
    bool used = false;
    for (final row in store.list('ledger_account')) {
      if ((row['_company'] ?? row['company_id']) != companyId) continue;
      if (row['role'] == role) used = true;
    }
    if (used) return 0;
    if (_exists(store, companyId, code, nameAr, nameEn)) return 0;
    store.put(
      type: 'ledger_account',
      id: '$companyId:$code',
      payload: <String, dynamic>{
        'id': '$companyId:$code',
        'code': code,
        'name_ar': nameAr,
        'name_en': nameEn,
        'account_type': 'asset',
        'normal_balance': 'debit',
        'is_posting': 1,
        'parent_account_id': '$companyId:$parent',
        'currency': _currency(store, companyId),
        'currencies': _currency(store, companyId),
        'fx_rate': 1,
        'role': role,
        'is_system': 1,
        'is_active': 1,
        '_company': companyId,
        'source': 'agent_seed',
      },
    );
    return 1;
  }

  static String _currency(LocalEntityStore store, String company) {
    final row = store.get('company', company);
    return '${row?['functional_currency'] ?? row?['currency'] ?? 'YER'}';
  }

  static bool _exists(
    LocalEntityStore store,
    String company,
    String code,
    String nameAr,
    String nameEn,
  ) => store
      .list('ledger_account')
      .any(
        (row) =>
            (row['_company'] ?? row['company_id']) == company &&
            ('${row['code']}' == code ||
                '${row['name_ar'] ?? ''}'.trim() == nameAr ||
                '${row['name_en'] ?? ''}'.trim().toLowerCase() ==
                    nameEn.toLowerCase()),
      );
}
