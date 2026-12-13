import 'package:flutter/widgets.dart';

class ConnectStrings {
  const ConnectStrings(this.isArabic);
  final bool isArabic;
  String _t(String ar, String en) => isArabic ? ar : en;

  static ConnectStrings of(BuildContext context) =>
      ConnectStrings(Localizations.localeOf(context).languageCode == 'ar');

  // اسم العرض فقط (هيدر الشاشة) — عام لكل مواصلات التواصل (واتساب، ميتا، …)
  // دون تغيير أي معرّفات أو بيانات داخلية.
  String get title => _t('موصلات وتواصل', 'Communication channels');
  String get connectSettings =>
      _t('إعداد مساعد المبيعات الذكي', 'Smart sales assistant settings');
  String get subtitle => _t('مساعد المبيعات الذكي', 'Smart sales assistant');
  String get setup => _t('إعداد المساعد', 'Assistant setup');
  String get connected => _t('متصل', 'Connected');
  String get disconnected => _t('غير متصل', 'Not connected');
  String get stepWhatsApp => _t('رقم واتساب بزنس', 'WhatsApp Business');
  String get stepStore => _t('واجهة متجر التاجر', 'Merchant store API');
  String get stepMeta => _t('اعتماد Meta', 'Meta credentials');
  String get stepReview => _t('تفعيل وتجربة', 'Enable and test');
  String get whatsappNumber =>
      _t('رقم واتساب بصيغة دولية', 'WhatsApp number in E.164');
  String get assistantName => _t('اسم المساعد', 'Assistant name');
  String get locale => _t('اللهجة واللغة', 'Dialect and language');
  String get phoneNumberId =>
      _t('Phone Number ID من Meta', 'Meta Phone Number ID');
  String get wabaId =>
      _t('WhatsApp Business Account ID', 'WhatsApp Business Account ID');
  String get accessToken => _t('رمز الوصول الدائم', 'Access token');
  String get storeApiUrl =>
      _t('رابط HTTPS لواجهة المتجر', 'Store API HTTPS URL');
  String get storeApiKey => _t('مفتاح واجهة المتجر', 'Store API key');
  String get storefrontUrl =>
      _t('رابط المتجر للعملاء (HTTPS)', 'Customer-facing store URL (HTTPS)');
  String get appDownloadUrl => _t(
    'رابط تحميل تطبيق التاجر (HTTPS)',
    'Merchant app download URL (HTTPS)',
  );
  String get customPrompt =>
      _t('تعليمات خاصة بالمساعد', 'Custom assistant instructions');
  String get testConnection =>
      _t('فحص الاتصال وحفظ الرابط', 'Test connection and save URL');
  String get storeCheckedOnSave => _t(
    'سيتم فحص واجهة المتجر عند الحفظ؛ لا يوجد endpoint مستقل للفحص حالياً.',
    'The store API is checked when saved; there is no separate test endpoint currently.',
  );
  String get testMessageTo =>
      _t('رقم استلام رسالة الاختبار', 'Test message recipient');
  String get sendTest => _t('إرسال رسالة تجريبية', 'Send test message');
  String get oauth => _t('الربط عبر Meta OAuth', 'Connect through Meta OAuth');
  String get oauthUnavailable => _t(
    'يتطلب OAuth إعداد تطبيق Meta وبيانات Redirect على السيرفر. استخدم بيانات الربط اليدوي مؤقتاً.',
    'OAuth requires a Meta app and configured server redirect credentials. Use manual credentials for now.',
  );
  String get welcomeMessage => _t('رسالة الترحيب', 'Welcome message');
  String get nonRegisteredMessage =>
      _t('رسالة غير المسجل', 'Unregistered customer message');
  String get returnPolicy => _t('سياسة الإرجاع', 'Return policy');
  String get paymentMethods => _t('طرق الدفع', 'Payment methods');
  String get shippingZones => _t('مناطق الشحن', 'Shipping zones');
  String get faqs =>
      _t('الأسئلة الشائعة (سطر لكل سؤال)', 'FAQs (one per line)');
  String get assistantEnabled => _t('تشغيل المساعد', 'Enable assistant');
  String get featureProduct => _t('شرح المنتجات', 'Explain products');
  String get featurePayment => _t('شرح الدفع', 'Explain payments');
  String get featureUnregistered =>
      _t('توجيه غير المسجلين', 'Guide unregistered customers');
  String get featureWhatsApp =>
      _t('الرد الآلي عبر واتساب', 'WhatsApp auto-replies');
  String get featureReports => _t('تقارير المساعد', 'Assistant reports');
  String get featureWhatsAppContact => _t('إظهار زر واتساب لخدمة العملاء', 'Show customer WhatsApp contact button');
  String get availableStock => _t('المتاح', 'Available');
  String get saveSettings => _t('حفظ الإعدادات', 'Save settings');
  String get saved => _t('تم حفظ الإعدادات', 'Settings saved');
  String get pingOk => _t('تم الاتصال بواجهة المتجر', 'Store API is reachable');
  String get testOk => _t('تم إرسال رسالة الاختبار', 'Test message sent');
  String get invalidHttpsUrl => _t(
    'أدخل رابط HTTPS صالحاً بدون بيانات دخول.',
    'Enter a valid HTTPS URL without user credentials.',
  );
  String get invalidWhatsappNumber => _t(
    'أدخل رقم واتساب دولياً من 8 إلى 15 رقماً (مثال: +967700000000).',
    'Enter an international WhatsApp number with 8–15 digits (for example, +967700000000).',
  );
  String get offlineCachedStatus => _t(
    'أنت غير متصل؛ المعروض آخر حالة محفوظة محلياً وليس فحصاً حديثاً.',
    'Offline: showing the last locally cached status, not a live check.',
  );
  String get savedLocallyPending => _t(
    'تم الحفظ محلياً ووضع العملية بانتظار المزامنة؛ لم يؤكد السيرفر هذا التغيير بعد.',
    'Saved locally and marked pending sync; the server has not confirmed this change yet.',
  );
  String get genericError => _t(
    'تعذر إكمال العملية؛ تحقق من الإعدادات والصلاحية.',
    'Could not complete the operation. Check configuration and permissions.',
  );
  String get chooseMerchant =>
      _t('اختر الشركة/المتجر أولاً', 'Select a company/store first');
  String get chatTitle => _t('مساعد المتجر', 'Store assistant');
  String get chatHint => _t('اكتب سؤالك هنا…', 'Ask a question…');
  String get send => _t('إرسال', 'Send');
  String get contactWhatsApp => _t('تواصل عبر واتساب', 'Contact on WhatsApp');
  String get handover => _t('أريد التحدث إلى موظف', 'Talk to a person');
  String get checkout => _t('متابعة الشراء', 'Continue shopping');
  String get assistantUnavailable => _t(
    'المساعد غير متاح حالياً. يمكنك التواصل مع المتجر.',
    'The assistant is unavailable. Please contact the store.',
  );
  String get requiredField => _t('هذا الحقل مطلوب', 'This field is required');
  String get back => _t('السابق', 'Back');
  String get next => _t('التالي', 'Next');
  String get enable => _t('تفعيل', 'Enable');
  String get disable => _t('إيقاف', 'Disable');
  String get dialectYe => _t('العربية اليمنية', 'Yemeni Arabic');
  String get dialectSa => _t('العربية السعودية', 'Saudi Arabic');
  String get dialectEg => _t('العربية المصرية', 'Egyptian Arabic');
  String get english => 'English';
}
