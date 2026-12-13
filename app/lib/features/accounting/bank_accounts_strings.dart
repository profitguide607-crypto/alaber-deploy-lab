import 'package:flutter/material.dart';

class BankAccountsStrings {
  BankAccountsStrings(BuildContext context)
    : isArabic = Localizations.localeOf(context).languageCode == 'ar';
  final bool isArabic;
  String get title => _t('المحافظ والبنوك', 'Wallets and banks');
  String get company => _t('الشركة', 'Company');
  String get noCompany => _t(
    'لا توجد شركة متاحة ضمن صلاحياتك',
    'No company is available within your access',
  );
  String get noBanks => _t(
    'لا توجد حسابات بنكية؛ أضف أول حساب لإعداد دفتر الأستاذ.',
    'No bank accounts yet. Add one to configure the ledger.',
  );
  String get create => _t('إضافة حساب بنكي', 'Add bank account');
  String get wallets => _t('المحافظ الإلكترونية', 'Wallets');
  String get noWallets => _t(
    'لا توجد محافظ؛ أضف أول محفظة مرتبطة بدفتر الأستاذ.',
    'No wallets yet. Add a wallet linked to the ledger.',
  );
  String get createWallet => _t('إضافة محفظة', 'Add wallet');
  String get providerName => _t('مزود المحفظة', 'Wallet provider');
  String get currency => _t('العملة', 'Currency');
  String get paymentMethods => _t('طرق الدفع', 'Payment methods');
  String get createPaymentMethod => _t('إضافة طريقة دفع', 'Add payment method');
  String get transferType => _t('نوع التحويل', 'Transfer type');
  String get label => _t('الاسم الظاهر', 'Public label');
  String get instructions => _t('التعليمات', 'Instructions');
  String get bankTransfer => _t('تحويل بنكي', 'Bank transfer');
  String get walletTransfer => _t('تحويل محفظة', 'Wallet transfer');
  String get destination => _t('الوجهة', 'Destination');
  String get noPaymentMethods =>
      _t('لا توجد طرق دفع بعد.', 'No payment methods yet.');
  String get code => _t('رمز الحساب المحاسبي', 'Ledger account code');
  String get nameAr => _t('اسم الحساب بالعربية', 'Account name in Arabic');
  String get nameEn => _t('اسم الحساب بالإنجليزية', 'Account name in English');
  String get bankName => _t('اسم البنك', 'Bank name');
  String get last4 => _t('آخر أربعة أرقام فقط', 'Last four digits only');
  String get privacy => _t(
    'لا تدخل رقم الحساب كاملاً؛ نخزن آخر أربعة أرقام فقط.',
    'Do not enter the full account number; only the last four digits are stored.',
  );
  String get active => _t('نشط', 'Active');
  String get inactive => _t('معطل', 'Inactive');
  String get activate => _t('تفعيل الحساب', 'Activate account');
  String get deactivate => _t('تعطيل الحساب', 'Deactivate account');
  String get saved => _t(
    'تم إنشاء الحساب البنكي وربطه بدفتر الأستاذ',
    'Bank account created and linked to the ledger',
  );
  String get updated => _t('تم تحديث حالة الحساب', 'Account status updated');
  String get required => _t('هذا الحقل مطلوب', 'This field is required');
  String get invalid => _t('تحقق من قيمة الحقل', 'Check the field value');
  String get cancel => _t('إلغاء', 'Cancel');
  String get save => _t('حفظ', 'Save');
  String get retry => _t('إعادة المحاولة', 'Retry');
  String get error => _t(
    'تعذر تنفيذ العملية. تحقق من الصلاحية والاتصال.',
    'Could not complete the operation. Check access and connectivity.',
  );
  String get ledgers => _t('حساب الأستاذ', 'Ledger account');
  String _t(String ar, String en) => isArabic ? ar : en;
}
