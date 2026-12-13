import 'package:flutter/material.dart';

import 'floating_chat_frame.dart';

/// صفحة استضافة النافذة العائمة: خلفية معتمة خفيفة تُبقي سياق الشاشة
/// السابقة مرئياً، والنافذة في المنتصف قابلة للسحب والتحجيم.
class FloatingConversationPage extends StatelessWidget {
  const FloatingConversationPage({
    required this.title,
    required this.subtitle,
    required this.child,
    this.leading,
    super.key,
  });
  final String title, subtitle;
  final Widget child;
  final Widget? leading;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black38,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // نقر الخلفية يغلق النافذة (سلوك متوقع).
            GestureDetector(
              onTap: () => Navigator.of(context).maybePop(),
              child: const SizedBox.expand(),
            ),
            Center(
              child: FloatingChatFrame(
                title: title,
                subtitle: subtitle,
                leading: leading,
                onClose: () => Navigator.of(context).maybePop(),
                child: child,
              ),
            ),
          ],
        ),
      );
}
