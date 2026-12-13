import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

class ChatDeviceDownloads {
  static Future<String> save(Uint8List bytes, String name, String mime) async {
    final blob = web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mime));
    final url = web.URL.createObjectURL(blob);
    final link = web.HTMLAnchorElement()
      ..href = url
      ..download = name;
    link.click();
    Future<void>.delayed(
      const Duration(seconds: 30),
      () => web.URL.revokeObjectURL(url),
    );
    return 'طُلب التنزيل من المتصفح؛ المسار النهائي باختيار المستخدم';
  }

  static Future<int> clear() async => throw UnsupportedError(
    'المتصفح لا يسمح للتطبيق بحذف ملفات Downloads. احذف نسخ AlABER من مدير تنزيلات المتصفح؛ سجل السيرفر لا يتغير.',
  );
}
