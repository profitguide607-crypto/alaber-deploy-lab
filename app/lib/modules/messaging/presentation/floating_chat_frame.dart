import 'package:flutter/material.dart';

/// نافذة دردشة عائمة مستقلة — إطار مصقول بحدود وظل واضحين بفلسفة واتساب،
/// قابلة للسحب والتوسيع والتصغير والاستعادة والإغلاق.
/// يستخدمها كل من دردشة المراسلات ونافذة المساعد الذكي (إطار واحد).
class FloatingChatFrame extends StatefulWidget {
  const FloatingChatFrame({
    required this.title,
    required this.subtitle,
    required this.onClose,
    required this.child,
    this.leading,
    this.headerColor = const Color(0xff174d7b),
    super.key,
  });
  final String title, subtitle;
  final VoidCallback onClose;
  final Widget child;
  final Widget? leading;
  final Color headerColor;

  @override
  State<FloatingChatFrame> createState() => _FloatingChatFrameState();
}

class _FloatingChatFrameState extends State<FloatingChatFrame> {
  Offset _offset = const Offset(48, 64);
  Size _size = const Size(420, 620);
  bool _minimized = false, _maximized = false;

  static const double _minW = 300, _minH = 380;

  // حالة النافذة تُستعاد عند إعادة الفتح في نفس الجلسة (موضع وحجم ووضع).
  static final Map<String, ({Offset offset, Size size, bool max})> _saved = {};

  @override
  void initState() {
    super.initState();
    final saved = _saved[widget.title];
    if (saved != null) {
      _offset = saved.offset;
      _size = saved.size;
      _maximized = saved.max;
    }
  }

  @override
  void dispose() {
    _saved[widget.title] = (
      offset: _offset,
      size: _size,
      max: _maximized,
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final size = _maximized
        ? Size(screen.width, screen.height)
        : Size(
            _size.width.clamp(_minW, screen.width - 24),
            _size.height.clamp(_minH, screen.height - 24),
          );
    final offset = Offset(
      _offset.dx.clamp(0, (screen.width - size.width).clamp(0, double.infinity)),
      _offset.dy.clamp(0, (screen.height - size.height).clamp(0, double.infinity)),
    );
    return Stack(
      children: [
        Positioned(
          left: offset.dx,
          top: offset.dy,
          child: _minimized
              ? _miniBar()
              : _window(size, screen),
        ),
      ],
    );
  }

  Widget _miniBar() => Material(
    elevation: 10,
    borderRadius: BorderRadius.circular(999),
    child: InkWell(
      onTap: () => setState(() => _minimized = false),
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: widget.headerColor,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            widget.leading ?? const Icon(Icons.chat_bubble_outline, size: 18, color: Colors.white),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 180),
              child: Text(
                widget.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(width: 6),
            const Icon(Icons.open_in_full, size: 14, color: Colors.white70),
          ],
        ),
      ),
    ),
  );

  Widget _window(Size size, Size screen) => Material(
    elevation: 18,
    shadowColor: Colors.black45,
    borderRadius: BorderRadius.circular(16),
    child: Container(
      width: size.width,
      height: size.height,
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: widget.headerColor.withValues(alpha: .35), width: 1.4),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: Column(
          children: [
            // — رأس بأسلوب واتساب —
            GestureDetector(
              onPanUpdate: _maximized
                  ? null
                  : (d) => setState(() => _offset += d.delta),
              child: Container(
                color: widget.headerColor,
                padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
                child: Row(
                  children: [
                    if (widget.leading != null) widget.leading!,
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(widget.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Colors.white, fontWeight: FontWeight.w700)),
                          Text(widget.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Colors.white70, fontSize: 11)),
                        ],
                      ),
                    ),
                    _ctrl(Icons.remove, 'تصغير', () => setState(() => _minimized = true)),
                    _ctrl(
                      _maximized ? Icons.close_fullscreen : Icons.open_in_full,
                      _maximized ? 'استعادة' : 'تكبير',
                      () => setState(() => _maximized = !_maximized),
                    ),
                    _ctrl(Icons.close, 'إغلاق', widget.onClose),
                  ],
                ),
              ),
            ),
            // — مقبض تكبير من الحافة السفلية —
            Expanded(child: widget.child),
            if (!_maximized)
              GestureDetector(
                onPanUpdate: (d) => setState(() {
                  _size = Size(
                    _size.width + d.delta.dx,
                    _size.height + d.delta.dy,
                  );
                }),
                child: MouseRegion(
                  cursor: SystemMouseCursors.resizeDownRight,
                  child: Container(
                    height: 16,
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 10),
                    child: Icon(Icons.drag_handle,
                        size: 16,
                        color: widget.headerColor.withValues(alpha: .55)),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );

  Widget _ctrl(IconData icon, String tip, VoidCallback onTap) => Tooltip(
    message: tip,
    child: IconButton(
      visualDensity: VisualDensity.compact,
      onPressed: onTap,
      icon: Icon(icon, size: 20, color: Colors.white),
    ),
  );
}

/// فتح نافذة الدردشة العائمة فوق أي شاشة (بلا خلفية سوداء معتمة تمنع الرؤية).
Future<void> showFloatingChat({
  required BuildContext context,
  required String title,
  required String subtitle,
  required WidgetBuilder builder,
  Widget? leading,
}) =>
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'إغلاق النافذة',
      barrierColor: Colors.black26,
      pageBuilder: (_, _, _) => Stack(
        fit: StackFit.expand,
        children: [
          // مساحة الشاشة وراء النافذة تبقى مرئية
          const IgnorePointer(child: SizedBox.expand()),
          FloatingChatFrame(
            title: title,
            subtitle: subtitle,
            leading: leading,
            onClose: () => Navigator.of(context, rootNavigator: true).pop(),
            child: Builder(builder: builder),
          ),
        ],
      ),
    );
