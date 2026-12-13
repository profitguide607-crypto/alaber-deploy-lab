part of 'chat_engine_view.dart';

Text _chatEmoji(String emoji, double size) => Text(
  emoji,
  style: TextStyle(fontFamily: "ChatEmoji", fontSize: size),
);

mixin _ChatEngineBubbles on State<ChatEngineView> {
  ChatEngineController get engine;
  Future<void> options(Map<String, dynamic> message);
  Future<void> openMedia(Map<String, dynamic> message);
  Widget smartReplyStrip() => SizedBox(
    height: 44,
    child: ListView(
      scrollDirection: Axis.horizontal,
      children: [
        for (final reply in engine.smartReplies)
          Padding(
            padding: const EdgeInsets.all(4),
            child: ActionChip(
              label: SizedBox(
                width: 190,
                child: Text(
                  reply,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              onPressed: () {
                if (engine.live) engine.input.text = reply;
              },
            ),
          ),
      ],
    ),
  );

  Widget bubble(Map<String, dynamic> m) {
    final mine = m['sender'] == widget.repo.user,
        at = DateTime.tryParse('${m['created_at']}')?.toLocal(),
        body = '${m['body'] ?? ''}',
        kind = '${m['message_type'] ?? 'text'}';
    final status = '${m['status'] ?? 'sent'}',
        reactions = (m['reactions'] as List? ?? []);
    return GestureDetector(
      onLongPress: () => options(m),
      onHorizontalDragEnd: (d) {
        if ((d.primaryVelocity ?? 0) > 120) engine.selectReply(m);
      },
      child: Align(
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 520),
          margin: EdgeInsets.only(
            left: mine ? 36 : 0,
            right: mine ? 0 : 36,
            bottom: 10,
          ),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: mine ? const Color(0xffdcecf9) : Colors.white,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 12,
                    backgroundColor: const Color(0xff174d7b),
                    child: Icon(
                      mine ? Icons.person : Icons.support_agent,
                      size: 15,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      mine ? 'أنت' : '${m['sender_name'] ?? 'مشارك'}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Color(0xff174d7b),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  if (m['sender_type'] == 'customer')
                    const Icon(
                      Icons.verified_user_outlined,
                      size: 14,
                      color: Colors.teal,
                    ),
                ],
              ),
              if (m['forwarded_from_id'] != null)
                const Text(
                  'رسالة معاد توجيهها',
                  style: TextStyle(fontSize: 11, color: Colors.blueGrey),
                ),
              if (m['reply_to_id'] != null)
                Container(
                  margin: const EdgeInsets.symmetric(vertical: 6),
                  padding: const EdgeInsets.all(8),
                  decoration: const BoxDecoration(
                    color: Color(0xffeef4f8),
                    border: Border(
                      right: BorderSide(color: Color(0xff174d7b), width: 3),
                    ),
                  ),
                  child: Text(
                    engine.rows
                            .where((r) => r['id'] == m['reply_to_id'])
                            .map((r) => '${r['body']}')
                            .firstOrNull ??
                        'رد على رسالة سابقة محفوظة',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              const SizedBox(height: 6),
              Semantics(
                container: true,
                label: body,
                excludeSemantics: true,
                child: SelectableText(
                  body,
                  style: const TextStyle(
                    color: Color(0xff172f42),
                    height: 1.5,
                    fontFamilyFallback: ['ChatEmoji'],
                  ),
                ),
              ),
              if (kind == 'product_card' &&
                  (m['payload'] as Map?)?['product_id'] != null)
                ChatProductCard(
                  productId: '${(m['payload'] as Map)['product_id']}',
                ),
              if (kind == 'voice' && engine.transport is ChatBinaryTransport)
                LocalVoicePlayer(
                  bytesLoader: () async =>
                      (engine.transport as ChatBinaryTransport).engineBytes(
                        '${engine.path}/media/${Uri.encodeComponent('${m['id']}')}/content',
                      ),
                  mime: '${(m['payload'] as Map?)?['mime'] ?? 'audio/webm'}',
                  waveform: ((m['payload'] as Map?)?['waveform'] as List? ?? [])
                      .map((v) => (v as num).toDouble())
                      .toList(),
                ),
              if (['image', 'voice', 'video', 'file'].contains(kind))
                TextButton.icon(
                  onPressed: () => openMedia(m),
                  icon: Icon(
                    kind == 'image'
                        ? Icons.image_outlined
                        : kind == 'voice'
                        ? Icons.graphic_eq
                        : Icons.download,
                  ),
                  label: const Text('فتح أو تنزيل المرفق'),
                ),
              if (reactions.isNotEmpty)
                Text(
                  reactions.map((r) => (r as Map)['emoji']).join(' '),
                  style: const TextStyle(fontFamily: 'ChatEmoji', fontSize: 18),
                ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (at != null)
                    Text(
                      '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}',
                      style: const TextStyle(
                        fontSize: 10,
                        color: Colors.blueGrey,
                      ),
                    ),
                  IconButton(
                    tooltip: 'خيارات الرسالة',
                    onPressed: () => options(m),
                    icon: const Icon(Icons.more_horiz, size: 18),
                  ),
                  if (mine)
                    Tooltip(
                      message: widget.repo.local
                          ? 'حُفظ على هذا الجهاز'
                          : status == 'read'
                          ? 'قرأه المستلمون'
                          : status == 'delivered'
                          ? 'تم التوصيل'
                          : 'حُفظ في السيرفر',
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(start: 6),
                        child: Icon(
                          status == 'sent' || widget.repo.local
                              ? Icons.check
                              : Icons.done_all,
                          size: 16,
                          color: status == 'read' && !widget.repo.local
                              ? Colors.blue
                              : Colors.grey,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
