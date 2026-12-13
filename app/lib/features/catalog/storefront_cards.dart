import 'package:flutter/material.dart';

import '../../core/localization/app_strings.dart';
import 'catalog_image_view.dart';
import 'catalog_models.dart';
import 'storefront_settings.dart';

Color storefrontColor(String hex) =>
    Color(int.parse('FF${hex.substring(1)}', radix: 16));
Color storefrontForeground(Color color) =>
    color.computeLuminance() > .179 ? Colors.black : Colors.white;

/// Real Flutter surfaces, not screenshots. Tilt is pointer-driven and respects
/// reduced motion. Category actions target the existing catalog slug filter.
class StorefrontCards extends StatelessWidget {
  const StorefrontCards({
    super.key,
    required this.settings,
    required this.companyName,
    required this.categories,
    required this.onCategory,
  });
  final StorefrontSettings settings;
  final String companyName;
  final List<CatalogCategory> categories;
  final ValueChanged<String> onCategory;
  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final color = storefrontColor(settings.primary),
        accent = storefrontColor(settings.accent);
    final foreground = storefrontForeground(color);
    final map = {for (final c in categories) c.id: c};
    // Configured category cards disappear rather than linking a missing type.
    final cards = settings.cards
        .where((c) => c.categoryId.isEmpty || map.containsKey(c.categoryId))
        .toList();
    if (cards.isEmpty) {
      cards.addAll(
        categories.map(
          (c) => StorefrontCard(
            id: c.id,
            title: c.nameFor(s.isArabic),
            categoryId: c.id,
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _DepthCard(
          motion: settings.motion,
          color: color,
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  companyName.isEmpty ? 'Yemen fast' : companyName,
                  style: Theme.of(context).textTheme.labelLarge
                      ?.copyWith(color: foreground, letterSpacing: 2),
                ),
                const SizedBox(height: 12),
                Text(
                  s.isArabic
                      ? 'أهلًا بك، اختيارات تستحقك'
                      : 'Welcome, discover your next favorite',
                  style: TextStyle(color: foreground, fontSize: 14),
                ),
                const SizedBox(height: 10),
                Semantics(
                  header: true,
                  child: Text(
                    settings.title.isEmpty ? s.welcome : settings.title,
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      color: foreground,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  settings.subtitle.isEmpty ? s.subtitle : settings.subtitle,
                  style: Theme.of(context).textTheme.bodyLarge
                      ?.copyWith(color: foreground),
                ),
                const SizedBox(height: 14),
                Container(
                  height: 4,
                  width: 56,
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (settings.announcement.isNotEmpty) ...[
          const SizedBox(height: 14),
          StorefrontAnnouncement(
            text: settings.announcement,
            color: color,
            motion: settings.motion,
          ),
        ],
        if (cards.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text(
            s.isArabic ? 'اكتشف أقسام المتجر' : 'Explore the store',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 240 * MediaQuery.textScalerOf(context).scale(14) / 14,
            child: LayoutBuilder(
              builder: (context, constraints) => ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: cards.length,
                clipBehavior: Clip.none,
                separatorBuilder: (_, _) => const SizedBox(width: 14),
                itemBuilder: (context, index) {
                  final card = cards[index];
                  final category = map[card.categoryId];
                  return SizedBox(
                    width: constraints.maxWidth < 400
                        ? constraints.maxWidth * .88
                        : 290,
                    child: _DepthCard(
                      motion: settings.motion,
                      color: color,
                      onTap: category == null
                          ? null
                          : () => onCategory(category.slug),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: CatalogImageView(
                                url: card.image,
                                fit: BoxFit.contain,
                                semanticLabel: card.title,
                                fallback: Center(
                                  child: Icon(
                                    Icons.category_outlined,
                                    size: 68,
                                    color: accent,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  card.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: foreground,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                if (card.subtitle.isNotEmpty)
                                  Text(
                                    card.subtitle,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: foreground,
                                      fontSize: 13,
                                    ),
                                  ),
                                if (category != null)
                                  Text(
                                    s.isArabic
                                        ? 'تصفح المنتجات ←'
                                        : 'Browse products →',
                                    style: TextStyle(
                                      color: foreground,
                                      fontSize: 12,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _DepthCard extends StatefulWidget {
  const _DepthCard({
    required this.child,
    required this.color,
    required this.motion,
    this.onTap,
  });
  final Widget child;
  final Color color;
  final bool motion;
  final VoidCallback? onTap;
  @override
  State<_DepthCard> createState() => _DepthCardState();
}

class _DepthCardState extends State<_DepthCard> {
  bool active = false;
  @override
  Widget build(BuildContext context) {
    final motion = widget.motion && !MediaQuery.disableAnimationsOf(context);
    final child = AnimatedContainer(
      duration: motion ? const Duration(milliseconds: 220) : Duration.zero,
      transformAlignment: Alignment.center,
      transform: Matrix4.identity()
        ..setEntry(3, 2, .0008)
        ..rotateY(motion && active ? .035 : 0)
        ..rotateX(motion && active ? -.02 : 0),
      decoration: BoxDecoration(
        color: widget.color,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: widget.color.withValues(alpha: .20),
            blurRadius: active ? 24 : 16,
            offset: const Offset(0, 9),
          ),
        ],
        border: Border.all(color: Colors.white.withValues(alpha: .25)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onTap,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    (storefrontForeground(widget.color) == Colors.white
                            ? Colors.black
                            : Colors.white)
                        .withValues(alpha: .08),
                    Colors.transparent,
                  ],
                ),
              ),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
    return MouseRegion(
      onEnter: (_) => setState(() => active = true),
      onExit: (_) => setState(() => active = false),
      child: Listener(
        onPointerDown: (_) => setState(() => active = true),
        onPointerUp: (_) => setState(() => active = false),
        onPointerCancel: (_) => setState(() => active = false),
        child: child,
      ),
    );
  }
}

class StorefrontAnnouncement extends StatefulWidget {
  const StorefrontAnnouncement({
    super.key,
    required this.text,
    required this.color,
    required this.motion,
  });
  final String text;
  final Color color;
  final bool motion;
  @override
  State<StorefrontAnnouncement> createState() => _StorefrontAnnouncementState();
}

class _StorefrontAnnouncementState extends State<StorefrontAnnouncement>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 16),
  );
  bool paused = false;
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final moving =
        widget.motion &&
        !paused &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
    if (moving && !_controller.isAnimating) _controller.repeat();
    if (!moving && _controller.isAnimating) _controller.stop();
    return Container(
      padding: const EdgeInsetsDirectional.only(
        start: 16,
        end: 4,
        top: 8,
        bottom: 8,
      ),
      decoration: BoxDecoration(
        color: widget.color,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Icon(
            Icons.campaign_outlined,
            color: storefrontForeground(widget.color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Semantics(
              label: widget.text,
              liveRegion: false,
              child: ExcludeSemantics(
                child: ClipRect(
                  child: AnimatedBuilder(
                    animation: _controller,
                    builder: (context, _) => Transform.translate(
                      offset: Offset(
                        moving ? 12 * (.5 - _controller.value) : 0,
                        0,
                      ),
                      child: Text(
                        widget.text,
                        style: TextStyle(
                          color: storefrontForeground(widget.color),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (widget.motion && !MediaQuery.disableAnimationsOf(context))
            IconButton(
              tooltip: paused ? 'تشغيل حركة الإعلان' : 'إيقاف حركة الإعلان',
              onPressed: () => setState(() => paused = !paused),
              icon: Icon(
                paused ? Icons.play_arrow : Icons.pause,
                size: 20,
                color: storefrontForeground(widget.color),
              ),
            ),
        ],
      ),
    );
  }
}
