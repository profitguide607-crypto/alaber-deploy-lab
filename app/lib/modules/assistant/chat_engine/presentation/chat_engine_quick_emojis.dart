import 'package:flutter/material.dart';

class ChatEngineQuickEmojis extends StatelessWidget {
  const ChatEngineQuickEmojis({required this.onSelect, super.key});

  final ValueChanged<String> onSelect;

  static const emojis = ['❤️', '👍', '😂', '😊', '🙏', '🎉'];

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 42,
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsetsDirectional.only(start: 6, end: 6),
      child: Row(
        children: [
          for (final emoji in emojis)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Tooltip(
                message: emoji,
                child: IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () => onSelect(emoji),
                  icon: Text(emoji, style: const TextStyle(fontSize: 21)),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}
