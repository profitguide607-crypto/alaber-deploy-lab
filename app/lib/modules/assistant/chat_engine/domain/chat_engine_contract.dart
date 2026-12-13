import 'dart:typed_data';
import 'dart:async';

const chatRetentionNotice =
    'عذراً، هذه الدردشة محفوظة كسجل لضمان جودة الخدمة، ولا يمكن حذفها لأنها ليست مراسلات شخصية. الدردشة محفوظة لحماية حقوق الطرفين.';
const chatNotificationChannel = 'ALABER_CHAT_CHANNEL';
const chatThemes = <String, String>{
  'rose': 'وردي هادئ',
  'white': 'أبيض',
  'mint': 'نعناعي',
  'sand': 'رملي',
  'sky': 'سماوي',
  'dark': 'ليلي',
};

abstract interface class ChatEngineTransport {
  Future<dynamic> engine(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? data,
  });
  Future<Stream<Map<String, dynamic>>> connectEngine(String room);
  void typingEngine(String room, bool active);
  Future<void> disconnectEngine();
}

abstract interface class ChatBinaryTransport {
  Future<Uint8List> engineBytes(String path);
  Future<void> engineUpload(String path, Uint8List bytes);
}
