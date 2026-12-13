import 'package:flutter/material.dart';

class CustomerCollectionsStrings {
  CustomerCollectionsStrings(BuildContext context)
    : isArabic = Localizations.localeOf(context).languageCode == 'ar';
  final bool isArabic;
  String get title =>
      _t('تحصيل فواتير العملاء', 'Customer invoice collections');
  String get company => _t('الشركة', 'Company');
  String get noCompany => _t(
    'لا توجد شركة متاحة لهذا الحساب.',
    'No company is available for this account.',
  );
  String get forbidden => _t(
    'هذه الصفحة تتطلب صلاحية قراءة المحاسبة وتسجيل المدفوعات.',
    'This page requires accounting-read and payment-write access.',
  );
  String get search => _t(
    'ابحث برقم الفاتورة أو الطلب أو اسم العميل',
    'Search by invoice, order, or customer',
  );
  String get find => _t('بحث', 'Search');
  String get noInvoices => _t('لا توجد فواتير مستحقة', 'No open invoices');
  String get retry => _t('إعادة المحاولة', 'Retry');
  String get collect => _t('تسجيل قبض', 'Record receipt');
  String get outstanding => _t('المتبقي', 'Outstanding');
  String get paid => _t('المحصل', 'Paid');
  String get amount => _t('مبلغ القبض', 'Receipt amount');
  String get method => _t('وسيلة الدفع', 'Payment method');
  String get cash => _t('نقداً / صندوق', 'Cash');
  String get bankTransfer => _t('تحويل بنكي', 'Bank transfer');
  String get card => _t('بطاقة', 'Card');
  String get online => _t('دفع إلكتروني', 'Online');
  String get other => _t('أخرى', 'Other');
  String get bank => _t('حساب الإيداع البنكي', 'Deposit bank account');
  String get noBanks => _t(
    'لا توجد حسابات بنكية نشطة.',
    'No active bank accounts; add one or choose cash.',
  );
  String get required => _t('هذا الحقل مطلوب', 'This field is required');
  String get invalidAmount => _t(
    'أدخل مبلغاً صحيحاً ضمن الرصيد المتبقي',
    'Enter a valid amount no greater than the balance due',
  );
  String get saved => _t('تم تسجيل سند القبض', 'Receipt recorded');
  String get pendingOffline => _t(
    'حُفظ طلب القبض محلياً ولم يُرحّل بعد؛ ستبقى الفاتورة غير مسددة حتى تأكيد السيرفر.',
    'Receipt request is queued locally and not posted; the invoice remains unpaid until server confirmation.',
  );
  String get error => _t(
    'تعذر تسجيل القبض. تحقق من الصلاحية والاتصال ثم أعد المحاولة.',
    'Could not record receipt. Check access and connectivity, then retry.',
  );
  String get retrySame => _t(
    'ستُعاد المحاولة بالمفتاح نفسه لضمان عدم تكرار القبض.',
    'Retry uses the same idempotency key to prevent duplicate receipts.',
  );
  String get cancel => _t('إلغاء', 'Cancel');
  String get save => _t('تسجيل', 'Record');
  String minorAmount(int amount, String currency) =>
      _t('$amount وحدة صغرى ($currency)', '$amount minor units ($currency)');
  String get invoice => _t('الفاتورة', 'Invoice');
  String get order => _t('الطلب', 'Order');
  String get customer => _t('العميل', 'Customer');
  String _t(String ar, String en) => isArabic ? ar : en;
}
