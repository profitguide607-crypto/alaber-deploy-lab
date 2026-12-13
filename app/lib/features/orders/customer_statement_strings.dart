import 'package:flutter/material.dart';

class CustomerStatementStrings {
  CustomerStatementStrings(BuildContext context)
    : isArabic = Localizations.localeOf(context).languageCode == 'ar';
  final bool isArabic;
  String get title => _t('العملاء وكشوف الحساب', 'Customers & statements');
  String get company => _t('الشركة', 'Company');
  String get findCustomer => _t(
    'ابحث عن عميل بالاسم أو الهاتف أو البريد',
    'Search customers by name, phone, or email',
  );
  String get selectCustomer => _t('اختر العميل', 'Choose a customer');
  String get noCustomers =>
      _t('لا يوجد عملاء مطابقون', 'No matching customers');
  String get selectCompany => _t(
    'لا توجد شركة متاحة ضمن صلاحياتك',
    'No company is available within your access',
  );
  String get chooseCustomer => _t(
    'اختر عميلاً لعرض كشف حسابه',
    'Choose a customer to view their statement',
  );
  String get dateRange => _t('الفترة', 'Date range');
  String get opening => _t('الرصيد الافتتاحي', 'Opening balance');
  String get debit => _t('مدين', 'Debit');
  String get credit => _t('دائن', 'Credit');
  String get closing => _t('الرصيد الختامي', 'Closing balance');
  String get noMovements => _t(
    'لا توجد حركة مرحّلة في هذه الفترة',
    'No posted movements in this period',
  );
  String customerType(String value) => switch (value) {
    'guest' => _t('ضيف', 'Guest'),
    'cash' => _t('نقدي', 'Cash'),
    'credit' => _t('آجل معتمد', 'Approved credit'),
    _ => value,
  };
  String minorAmount(int amount, String currency) =>
      _t('$amount وحدة صغرى ($currency)', '$amount minor units ($currency)');
  String get permission => _t(
    'عرض كشوف العملاء يتطلب صلاحية accounting:read للشركة.',
    'Customer statements require accounting:read for the selected company.',
  );
  String get loadError => _t(
    'تعذر تحميل البيانات. تحقق من الاتصال والصلاحية ثم أعد المحاولة.',
    'Could not load data. Check connectivity and access, then retry.',
  );
  String get search => _t('بحث العملاء', 'Search customers');
  String get retry => _t('إعادة المحاولة', 'Retry');
  String _t(String ar, String en) => isArabic ? ar : en;
}
