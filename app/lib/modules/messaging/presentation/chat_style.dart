import 'package:flutter/material.dart';

const chatNavy = Color(0xff174d7b), chatPink = Color(0xfffff4f7);

class ChatBackground extends StatelessWidget {
  const ChatBackground({required this.child, super.key});
  final Widget child;
  @override
  Widget build(BuildContext context) => ColoredBox(
    color: chatPink,
    child: CustomPaint(painter: const _Texture(), child: child),
  );
}

class _Texture extends CustomPainter {
  const _Texture();
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xfff4dce5)
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    for (double y = 18; y < size.height; y += 62) {
      for (double x = 18; x < size.width; x += 62) {
        canvas.drawCircle(Offset(x, y), 5, paint);
        canvas.drawLine(Offset(x + 15, y + 14), Offset(x + 22, y + 7), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _Texture oldDelegate) => false;
}

Color conversationColor(String value) => switch (value) {
  'new' => const Color(0xff2385d8),
  'followup' => const Color(0xff23745b),
  'important' => const Color(0xffa23f76),
  'resolved' => const Color(0xff6b6ca1),
  _ => chatNavy,
};
String friendlyChatError() =>
    'لم تكتمل العملية. تحقق من اتصالك وصلاحيتك ثم حاول مجددًا؛ بقي نصك محفوظًا في النافذة.';
