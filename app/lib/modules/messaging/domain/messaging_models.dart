/// Transport-neutral projections; room membership is never inferred from phone,
/// order ownership, chat text or a model response.
class ChatPerson {
  const ChatPerson(this.id, this.name, {this.phone = ''});
  final String id, name, phone;
  factory ChatPerson.fromJson(Map<String, dynamic> r) => ChatPerson(
    '${r['id']}',
    '${r['name'] ?? ''}',
    phone: '${r['phone'] ?? ''}',
  );
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'phone': phone};
}

class ChatRoom {
  const ChatRoom(
    this.id,
    this.title,
    this.kind,
    this.state, {
    this.label = '',
    this.archived = false,
    this.hidden = false,
    this.pinned = false,
    this.unread = 0,
  });
  final String id, title, kind, state, label;
  final bool archived, hidden, pinned;
  final int unread;
  factory ChatRoom.fromJson(Map<String, dynamic> r) => ChatRoom(
    '${r['id']}',
    '${r['title']}',
    '${r['kind']}',
    '${r['state']}',
    label: '${r['label'] ?? ''}',
    archived: r['archived'] == true || r['archived'] == 1,
    hidden: r['hidden'] == true || r['hidden'] == 1,
    pinned: r['pinned'] == true || r['pinned'] == 1,
    unread: (r['unread_count'] as num?)?.toInt() ?? 0,
  );
}

class ChatMessage {
  const ChatMessage(
    this.id,
    this.sender,
    this.body,
    this.created,
    this.local, {
    this.senderName = 'مشارك',
  });
  final String senderName;
  final String id, sender, body, created;
  final bool local;
  factory ChatMessage.fromJson(Map<String, dynamic> r, {required bool local}) =>
      ChatMessage(
        '${r['id']}',
        '${r['sender']}',
        '${r['body']}',
        '${r['created_at']}',
        local,
        senderName: '${r['sender_name'] ?? 'مشارك'}',
      );
}

abstract class MessagingPort {
  String get user;
  bool get valid;
  bool get local;
  bool get canManage;
  Future<List<ChatRoom>> rooms();
  Future<List<ChatPerson>> agents();
  Future<List<ChatPerson>> candidates();
  Future<List<ChatMessage>> messages(String room);
  Future<String> create(String title, String kind, List<String> invitees);
  Future<void> accept(String room);
  Future<void> leave(String room);
  Future<void> send(String room, String body, String nonce);
  Future<void> label(String room, String value);
  Future<void> enroll(
    String user,
    String publicName,
    String phone,
    bool active,
  );
}

String chatText(String value, {int max = 4000}) {
  final text = value.trim();
  if (text.isEmpty ||
      text.length > max ||
      text.contains('\u0000') ||
      RegExp(r'[\u202a-\u202e\u2066-\u2069]').hasMatch(text)) {
    throw StateError('messaging_input_invalid');
  }
  return text;
}

const chatLabels = {
  '': 'الكل',
  'new': 'عميل جديد',
  'followup': 'متابعة',
  'important': 'مهم',
  'resolved': 'منتهية',
  'pending': 'طلب معلق',
  'vip': 'VIP',
  'paid': 'تم الدفع — تصنيف يدوي وليس إثبات سداد',
};
