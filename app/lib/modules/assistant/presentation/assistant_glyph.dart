import 'package:flutter/material.dart';

import '../domain/assistant_intent.dart';

/// One commerce metaphor per persona, drawn on a shared 24x24 optical grid.
/// Everything is deterministic vector: no bitmap, no network asset and no
/// generated portrait. Stroke weight never drops below 1.7 grid units so the
/// mark stays legible at 24 px in a header slot and at 42 px on the dock.
enum AssistantGlyphKind { basket, headset, sparkle, storefront }

AssistantGlyphKind assistantGlyphFor(AssistantPersona persona) =>
    switch (persona) {
      AssistantPersona.sales => AssistantGlyphKind.basket,
      AssistantPersona.customerService => AssistantGlyphKind.headset,
      AssistantPersona.personal => AssistantGlyphKind.sparkle,
      AssistantPersona.merchant => AssistantGlyphKind.storefront,
    };

String assistantGlyphLabel(
  AssistantGlyphKind kind, {
  required bool ar,
}) => switch (kind) {
  AssistantGlyphKind.basket => ar ? 'سلة وطلب' : 'Basket and checkout',
  AssistantGlyphKind.headset => ar ? 'دعم ومتابعة' : 'Support and follow-up',
  AssistantGlyphKind.sparkle => ar ? 'اكتشاف وإرشاد' : 'Discovery and guidance',
  AssistantGlyphKind.storefront =>
    ar ? 'متجر ومؤشرات' : 'Storefront and metrics',
};

class AssistantGlyphPainter extends CustomPainter {
  const AssistantGlyphPainter({
    required this.kind,
    required this.color,
    this.stroke = 1.8,
  });

  final AssistantGlyphKind kind;
  final Color color;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / 24.0;
    canvas.save();
    canvas.scale(scale);
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    switch (kind) {
      case AssistantGlyphKind.basket:
        _basket(canvas, line);
      case AssistantGlyphKind.headset:
        _headset(canvas, line, fill);
      case AssistantGlyphKind.sparkle:
        _sparkle(canvas, line, fill);
      case AssistantGlyphKind.storefront:
        _storefront(canvas, line);
    }
    canvas.restore();
  }

  void _basket(Canvas canvas, Paint line) {
    canvas.drawPath(
      Path()
        ..moveTo(7.9, 9.4)
        ..cubicTo(8.1, 5.5, 15.9, 5.5, 16.1, 9.4),
      line,
    );
    canvas.drawLine(const Offset(4.7, 9.7), const Offset(19.3, 9.7), line);
    canvas.drawPath(
      Path()
        ..moveTo(5.9, 9.7)
        ..lineTo(7.3, 18.0)
        ..cubicTo(7.4, 18.7, 7.9, 19.3, 8.7, 19.3)
        ..lineTo(15.3, 19.3)
        ..cubicTo(16.1, 19.3, 16.6, 18.7, 16.7, 18.0)
        ..lineTo(18.1, 9.7),
      line,
    );
    canvas.drawLine(const Offset(9.9, 12.4), const Offset(10.4, 16.7), line);
    canvas.drawLine(const Offset(14.1, 12.4), const Offset(13.6, 16.7), line);
  }

  void _headset(Canvas canvas, Paint line, Paint fill) {
    canvas.drawPath(
      Path()
        ..moveTo(5.9, 12.8)
        ..cubicTo(5.9, 6.2, 18.1, 6.2, 18.1, 12.8),
      line,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(4.3, 11.9, 3.2, 5.5),
        const Radius.circular(1.6),
      ),
      line,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(16.5, 11.9, 3.2, 5.5),
        const Radius.circular(1.6),
      ),
      line,
    );
    canvas.drawPath(
      Path()
        ..moveTo(17.6, 16.6)
        ..cubicTo(17.6, 20.0, 13.6, 20.2, 11.4, 18.8),
      line,
    );
    canvas.drawCircle(const Offset(10.4, 18.6), 0.85, fill);
  }

  void _sparkle(Canvas canvas, Paint line, Paint fill) {
    canvas.drawPath(
      Path()
        ..moveTo(11.2, 3.6)
        ..cubicTo(12.1, 9.0, 13.8, 10.7, 19.2, 11.6)
        ..cubicTo(13.8, 12.5, 12.1, 14.2, 11.2, 19.6)
        ..cubicTo(10.3, 14.2, 8.6, 12.5, 3.2, 11.6)
        ..cubicTo(8.6, 10.7, 10.3, 9.0, 11.2, 3.6)
        ..close(),
      line,
    );
    canvas.drawCircle(const Offset(18.4, 18.4), 1.35, fill);
  }

  void _storefront(Canvas canvas, Paint line) {
    canvas.drawPath(
      Path()
        ..moveTo(4.4, 9.0)
        ..lineTo(6.2, 4.7)
        ..lineTo(17.8, 4.7)
        ..lineTo(19.6, 9.0),
      line,
    );
    canvas.drawLine(const Offset(4.4, 9.2), const Offset(19.6, 9.2), line);
    canvas.drawPath(
      Path()
        ..moveTo(6.4, 9.2)
        ..lineTo(6.4, 18.5)
        ..cubicTo(6.4, 19.0, 6.8, 19.4, 7.3, 19.4)
        ..lineTo(16.7, 19.4)
        ..cubicTo(17.2, 19.4, 17.6, 19.0, 17.6, 18.5)
        ..lineTo(17.6, 9.2),
      line,
    );
    canvas.drawPath(
      Path()
        ..moveTo(9.2, 16.6)
        ..lineTo(11.5, 13.9)
        ..lineTo(13.3, 15.3)
        ..lineTo(15.5, 12.1),
      line,
    );
    canvas.drawPath(
      Path()
        ..moveTo(15.5, 12.1)
        ..lineTo(15.5, 14.2)
        ..moveTo(15.5, 12.1)
        ..lineTo(13.4, 12.1),
      line,
    );
  }

  @override
  bool shouldRepaint(AssistantGlyphPainter old) =>
      old.kind != kind || old.color != color || old.stroke != stroke;
}

/// Glyph only, sized for tiny slots. Decorative by design: the caller owns the
/// accessible label so a screen reader never announces a bare picture.
class AssistantGlyph extends StatelessWidget {
  const AssistantGlyph({
    required this.kind,
    this.color = Colors.white,
    this.size = 24,
    super.key,
  });

  final AssistantGlyphKind kind;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(
      painter: AssistantGlyphPainter(kind: kind, color: color),
      isComplex: false,
      willChange: false,
    ),
  );
}

/// Persona mark for the floating dock: one glyph on a soft two-tone disc.
/// Size stays small on purpose (40–48 px) so the button never covers content.
class AssistantMark extends StatelessWidget {
  const AssistantMark({
    this.persona = AssistantPersona.customerService,
    this.size = 42,
    super.key,
  });

  final AssistantPersona persona;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final kind = assistantGlyphFor(persona);
    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              scheme.primary,
              Color.lerp(scheme.primary, Colors.black, .28)!,
            ],
          ),
        ),
        child: Center(
          child: AssistantGlyph(kind: kind, size: size * .58),
        ),
      ),
    );
  }
}
