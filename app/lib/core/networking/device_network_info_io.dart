import 'dart:io';

/// R178: التقاط عنوان IP المحلي للجهاز (ويندوز/أندرويد) لعرضه في إعدادات
/// الاتصال والمزامنة — أول واجهة IPv4 غير Loopback إن وُجدت.
Future<String?> deviceLocalIpv4() async {
  try {
    final interfaces = await NetworkInterface.list();
    for (final interface in interfaces) {
      for (final address in interface.addresses) {
        if (!address.isLoopback && address.type == InternetAddressType.IPv4) {
          return address.address;
        }
      }
    }
  } catch (_) {
    // لا صلاحية/لا واجهة؟ تبقى القيمة فارغة بلا أي كسر.
  }
  return null;
}
