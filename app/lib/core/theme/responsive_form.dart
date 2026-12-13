import 'package:flutter/material.dart';

/// A form uses horizontal room before adding scroll depth. It remains a single
/// column on phones and at large accessibility text scales. The surrounding
/// AlertDialog owns fixed title/actions; only this body's fields scroll.
class ResponsiveFormGrid extends StatelessWidget {
  const ResponsiveFormGrid({
    super.key,
    required this.children,
    this.mainAxisSize = MainAxisSize.min,
    this.crossAxisAlignment = CrossAxisAlignment.start,
  });
  final List<Widget> children;
  final MainAxisSize mainAxisSize;
  final CrossAxisAlignment crossAxisAlignment;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
      final columns = box.maxWidth >= 650 * scale ? 2 : 1;
      final gap = 16.0;
      final width = (box.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final child in children)
            if (!(child is SizedBox &&
                child.child == null &&
                child.width == null))
              SizedBox(
                width:
                    child is Column ||
                        child is Text ||
                        child is Row ||
                        child is ResponsiveFormFullWidth
                    ? box.maxWidth
                    : width,
                child: child,
              ),
        ],
      );
    },
  );
}

class ResponsiveFormFullWidth extends StatelessWidget {
  const ResponsiveFormFullWidth({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => child;
}
