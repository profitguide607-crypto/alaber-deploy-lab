import 'package:flutter/material.dart';

/// R163: شريط تنقّل المستندات بفلسفة شاشة الكتالوج — رمزا
/// «السابق/التالي» ورقم المستند بينهما. مُعاد استخدامه بين شاشة
/// المستودع وتبويبات الحسابات بدل نسخ مكرر.
class DocumentNavBar extends StatelessWidget {
  const DocumentNavBar({
    super.key,
    required this.index,
    required this.count,
    required this.label,
    required this.onMoved,
    this.previousTooltip = 'السابق',
    this.nextTooltip = 'التالي',
  });

  final int index;
  final int count;
  final String label;
  final ValueChanged<int> onMoved;
  final String previousTooltip;
  final String nextTooltip;

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return const SizedBox.shrink();
    return Row(
      children: [
        IconButton(
          tooltip: previousTooltip,
          onPressed: index <= 0 ? null : () => onMoved(index - 1),
          icon: const Icon(Icons.chevron_right),
        ),
        Expanded(
          child: Text(
            '$label · ${index + 1} / $count',
            textAlign: TextAlign.center,
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        IconButton(
          tooltip: nextTooltip,
          onPressed: index >= count - 1 ? null : () => onMoved(index + 1),
          icon: const Icon(Icons.chevron_left),
        ),
      ],
    );
  }
}
