/// دليل الحسابات الافتراضي الكامل — أربعة مستويات:
/// رئيسي (1000…5000) ← فرعي ← تحليلي (حسابات ترحيل posting).
///
/// القواعد الملزمة:
/// 1) لا يُرحَّل قيد إلا على حساب تحليلي `posting == true`.
/// 2) الأسماء قابلة للتعديل من الشاشة، والأكواد ثابتة (مرجع الترحيل).
/// 3) كل حساب ورقة يحمل عملته الأساسية YER وقائمة عملات مسموحة وسعر صرف.
/// 4) البذر idempotent: لا يستبدل اسماً عدّله المستخدم، ولا يمسّ أرصدة.
library;

part 'default_chart_assets.dart';
part 'default_chart_other.dart';

/// أدوار الحسابات: تربط الشاشات بالحسابات دون الاعتماد على الكود الصريح،
/// فيبقى الربط صحيحاً لو أُعيدت تسمية الحساب من الإدارة.
abstract final class ChartRole {
  static const String cashDrawer = 'cash_drawer';
  static const String bank1 = 'bank_1';
  static const String bank2 = 'bank_2';
  static const String wallet1 = 'wallet_1';
  static const String wallet2 = 'wallet_2';
  static const String wallet3 = 'wallet_3';
  static const String codCollection = 'cod_collection';
  static const String customerCash1 = 'customer_cash_1';
  static const String customerCash2 = 'customer_cash_2';
  static const String customerCredit1 = 'customer_credit_1';
  static const String customerCredit2 = 'customer_credit_2';
  static const String receivableGeneral = 'receivable_general';
  static const String inventoryMain = 'inventory_main';
  static const String inventoryBranch = 'inventory_branch';
  static const String inventoryTransit = 'inventory_transit';
  static const String supplier1 = 'supplier_1';
  static const String supplier2 = 'supplier_2';
  static const String taxSales = 'tax_sales';
  static const String taxPurchase = 'tax_purchase';
  static const String deliveryIntermediary = 'delivery_intermediary';
  static const String deliveryFree = 'delivery_free';
  static const String deliveryOwn = 'delivery_own';
  static const String revenueStore = 'revenue_store';
  static const String revenuePos = 'revenue_pos';
  static const String revenueWholesale = 'revenue_wholesale';
  static const String revenueShipping = 'revenue_shipping';
  static const String cogs = 'cogs';
  static const String fxRealized = 'fx_realized';
  static const String fxUnrealized = 'fx_unrealized';
  static const String opexSalary = 'opex_salary';
  static const String opexRent = 'opex_rent';
  static const String opexMarketing = 'opex_marketing';
  static const String opexShipping = 'opex_shipping';
  static const String discountAllowed = 'discount_allowed';
  static const String salesReturns = 'sales_returns';
  static const String customerCredits = 'customer_credits';
}

class ChartAccount {
  const ChartAccount({
    required this.code,
    required this.nameAr,
    required this.nameEn,
    required this.type,
    required this.normalBalance,
    required this.posting,
    this.parent,
    this.role = '',
    this.currency = 'YER',
    this.currencies = const <String>['YER', 'USD', 'SAR'],
    this.fxRate = 1,
  });

  final String code;
  final String nameAr;
  final String nameEn;

  /// asset | liability | equity | revenue | expense
  final String type;

  /// debit | credit
  final String normalBalance;
  final bool posting;
  final String? parent;
  final String role;
  final String currency;
  final List<String> currencies;
  final num fxRate;

  bool get isLeaf => posting;

  Map<String, dynamic> toRow(String companyId) => <String, dynamic>{
    'id': '$companyId:$code',
    'code': code,
    'name_ar': nameAr,
    'name_en': nameEn,
    'account_type': type,
    'normal_balance': normalBalance,
    'is_posting': posting ? 1 : 0,
    if (parent != null) 'parent_account_id': '$companyId:$parent',
    'currency': currency,
    'currencies': currencies.join(','),
    'fx_rate': fxRate,
    'role': role,
    'is_system': 1,
    'is_active': 1,
    '_company': companyId,
    'source': 'default_chart',
  };
}

abstract final class DefaultChart {
  // أكواد ثابتة (const) تصلح كقيم افتراضية في دوال القيود.
  static const String codeCashDrawer = '1160';
  static const String codeBank1 = '1110';
  static const String codeBank2 = '1120';
  static const String codeWallet1 = '1130';
  static const String codeCodCollection = '1170';
  static const String codeReceivableGeneral = '1230';
  static const String codeCustomerCredit1 = '1220';
  static const String codeInventoryMain = '1310';
  static const String codeInventoryBranch = '1320';
  static const String codeSupplier1 = '2110';
  static const String codeTaxSales = '2210';
  static const String codeRevenueStore = '4110';
  static const String codeRevenueShipping = '4210';
  static const String codeCogs = '5110';
  static const String codeFxRealized = '5210';
  static const String codeDeliveryIntermediary = '2310';

  /// الهيكل الكامل. الترتيب مهم: الأب قبل الابن.
  static const List<ChartAccount> accounts = [
    ..._chartAssetAccounts,
    ..._chartOtherAccounts,
  ];

  /// أكواد حسابات الأوراق فقط — المرجع الوحيد المسموح للترحيل.
  static Set<String> get postingCodes => accounts
      .where((ChartAccount a) => a.isLeaf)
      .map((ChartAccount a) => a.code)
      .toSet();

  static Iterable<ChartAccount> get leaves =>
      accounts.where((ChartAccount a) => a.isLeaf);

  static ChartAccount? byRole(String role) {
    for (final ChartAccount a in accounts) {
      if (a.role == role) return a;
    }
    return null;
  }

  static ChartAccount? byCode(String code) {
    for (final ChartAccount a in accounts) {
      if (a.code == code) return a;
    }
    return null;
  }

  /// معرّف الحساب كما يُخزَّن: `<companyId>:<code>`.
  static String idFor(String companyId, String role) {
    final ChartAccount? a = byRole(role);
    if (a == null) throw StateError('دور حساب غير معروف: $role');
    return '$companyId:${a.code}';
  }

  /// كود الحساب المرتبط بدور (للتمرير إلى دوال القيود).
  static String codeFor(String role) {
    final ChartAccount? a = byRole(role);
    if (a == null) throw StateError('دور حساب غير معروف: $role');
    return a.code;
  }
}

/// أسماء افتراضية قابلة للتعديل لكل حساب (مثال: «بنك رقم 1» ← «بنك التضامن»).
typedef ChartRenames = Map<String, String>;

/// يزرع الدليل الافتراضي لشركة واحدة. idempotent:
/// - لا يُنشئ حساباً موجوداً، فلا يمسّ أرصدة ولا قيوداً.
/// - لا يستبدل اسماً عدّله المستخدم (إلا إذا مُرِّر في [renames] صراحةً).
int seedDefaultChart(
  Object store, {
  required String companyId,
  ChartRenames renames = const <String, String>{},
  String? functionalCurrency,
}) {
  if (functionalCurrency != null &&
      !RegExp(r'^[A-Z]{3}$').hasMatch(functionalCurrency)) {
    throw ArgumentError.value(functionalCurrency, 'functionalCurrency');
  }
  final dynamic s = store;
  int created = 0;
  for (final ChartAccount account in DefaultChart.accounts) {
    final String id = '$companyId:${account.code}';
    final Map<String, dynamic>? existing =
        s.get('ledger_account', id) as Map<String, dynamic>?;
    if (existing == null) {
      s.put(
        type: 'ledger_account',
        id: id,
        payload: {
          ...account.toRow(companyId),
          if (functionalCurrency != null) ...{
            'currency': functionalCurrency,
            'currencies': functionalCurrency,
          },
        },
      );
      created++;
      continue;
    }
    final String? rename = renames[account.code] ?? renames[account.role];
    if (rename != null && rename.trim().isNotEmpty) {
      s.put(
        type: 'ledger_account',
        id: id,
        payload: <String, dynamic>{
          ...existing,
          'name_ar': rename.trim(),
          'is_system': 1,
          'role': account.role,
        },
      );
    }
  }
  return created;
}

/// اسم الحساب المرتبط بدور من صفوف المخزن (للعرض في التقارير).
String? chartAccountName(List<Map<String, dynamic>> accounts, String role) {
  for (final Map<String, dynamic> row in accounts) {
    if (row['role'] == role) return '${row['name_ar'] ?? row['code']}';
  }
  return null;
}
