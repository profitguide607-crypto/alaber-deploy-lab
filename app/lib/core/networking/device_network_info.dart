// R178: التقاط بيانات الشبكة للجهاز حسب المنصة:
// ويندوز/أندرويد يقرأان IP محلياً (dart:io)، والويب يبقى بلا قراءة
// (قيد أمان المتصفح) عبر البديل الشرطي — بلا أي كسر في كليهما.
library;

export 'device_network_info_stub.dart'
    if (dart.library.io) 'device_network_info_io.dart';
