import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/localization/app_strings.dart';
import 'catalog_image_view.dart';

/// Shared catalog media: compact preview plus a swipeable, zoomable viewer.
class CatalogProductMedia extends StatefulWidget {
  const CatalogProductMedia({
    super.key,
    required this.references,
    this.videoUrl = '',
    this.height = 240,
    this.onDelete,
    this.onPrimary,
  });

  final List<String> references;
  final String videoUrl;
  final double height;
  final ValueChanged<int>? onDelete, onPrimary;

  @override
  State<CatalogProductMedia> createState() => _CatalogProductMediaState();
}

class _CatalogProductMediaState extends State<CatalogProductMedia> {
  int selected = 0;

  Widget image(String url, BoxFit fit) => CatalogImageView(
    url: url,
    fit: fit,
    fallback: const Icon(Icons.image_not_supported_outlined),
  );

  Future<void> _openGallery() async {
    if (widget.references.isEmpty) return;
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (_) => _FullScreenMediaGallery(
        references: widget.references,
        initialIndex: selected,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (selected >= widget.references.length) selected = 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: SizedBox(
            height: widget.height,
            child: ColoredBox(
              color: Theme.of(context).colorScheme.surfaceContainerLow,
              child: widget.references.isEmpty
                  ? const Icon(Icons.add_photo_alternate_outlined, size: 52)
                  : InkWell(
                      onTap: _openGallery,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          image(widget.references[selected], BoxFit.contain),
                          PositionedDirectional(
                            bottom: 8,
                            end: 8,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: Theme.of(context)
                                    .colorScheme
                                    .surface
                                    .withValues(alpha: .9),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.zoom_in, size: 16),
                                    const SizedBox(width: 4),
                                    Text(
                                      '${selected + 1}/${widget.references.length}',
                                      style: Theme.of(context).textTheme.labelSmall,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        ),
        if (widget.references.isNotEmpty)
          SizedBox(
            height: 76,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: 8),
              scrollDirection: Axis.horizontal,
              itemCount: widget.references.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) => _thumbnail(index),
            ),
          ),
        if (widget.onPrimary != null && widget.references.isNotEmpty)
          TextButton.icon(
            onPressed: () => widget.onPrimary!(selected),
            icon: const Icon(Icons.star_outline),
            label: Text(context.strings.isArabic ? 'تعيين صورة الغلاف' : 'Set cover image'),
          ),
        if (widget.videoUrl.isNotEmpty)
          OutlinedButton.icon(
            onPressed: _openVideo,
            icon: const Icon(Icons.play_circle_outline),
            label: Text(context.strings.isArabic ? 'مشاهدة الفيديو' : 'Watch video'),
          ),
      ],
    );
  }

  Widget _thumbnail(int index) => Semantics(
    button: true,
    label: context.strings.isArabic
        ? 'صورة ${index + 1}'
        : 'Image ${index + 1}',
    child: InkWell(
      onTap: () => setState(() => selected = index),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 66,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected == index
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).dividerColor,
            width: selected == index ? 2 : 1,
          ),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(13),
                child: image(widget.references[index], BoxFit.cover),
              ),
            ),
            if (widget.onDelete != null)
              PositionedDirectional(
                top: 0,
                end: 0,
                child: IconButton(
                  tooltip: context.strings.isArabic ? 'حذف الصورة' : 'Delete image',
                  constraints: const BoxConstraints(),
                  padding: const EdgeInsets.all(4),
                  onPressed: () => widget.onDelete!(index),
                  icon: const Icon(Icons.close, size: 18),
                ),
              ),
          ],
        ),
      ),
    ),
  );

  Future<void> _openVideo() async {
    try {
      final uri = Uri.tryParse(widget.videoUrl);
      if (uri == null || uri.scheme != 'https') {
        throw StateError('invalid_video');
      }
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        throw StateError('video_unavailable');
      }
    } catch (_) {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(context.strings.isArabic ? 'تعذر فتح الفيديو' : 'Could not open video'),
          content: Text(context.strings.isArabic ? 'تحقق من الرابط والاتصال ثم أعد المحاولة.' : 'Check the link and connection, then try again.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(context.strings.isArabic ? 'حسناً' : 'OK'),
            ),
          ],
        ),
      );
    }
  }
}

class _FullScreenMediaGallery extends StatefulWidget {
  const _FullScreenMediaGallery({
    required this.references,
    required this.initialIndex,
  });

  final List<String> references;
  final int initialIndex;

  @override
  State<_FullScreenMediaGallery> createState() => _FullScreenMediaGalleryState();
}

class _FullScreenMediaGalleryState extends State<_FullScreenMediaGallery> {
  late final PageController _controller = PageController(
    initialPage: widget.initialIndex,
  );
  late int _index = widget.initialIndex;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Dialog.fullscreen(
    backgroundColor: Colors.black,
    child: SafeArea(
      child: Stack(
        children: [
          PageView.builder(
            controller: _controller,
            itemCount: widget.references.length,
            onPageChanged: (index) => setState(() => _index = index),
            itemBuilder: (context, index) => Center(
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 4,
                child: CatalogImageView(
                  url: widget.references[index],
                  fit: BoxFit.contain,
                  fallback: const Icon(
                    Icons.image_not_supported_outlined,
                    color: Colors.white70,
                    size: 48,
                  ),
                ),
              ),
            ),
          ),
          PositionedDirectional(
            top: 8,
            start: 8,
            child: IconButton(
              tooltip: context.strings.isArabic ? 'إغلاق' : 'Close',
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close, color: Colors.white),
            ),
          ),
          PositionedDirectional(
            top: 16,
            end: 16,
            child: Text(
              context.strings.isArabic
                  ? '${_index + 1} / ${widget.references.length}'
                  : 'Image ${_index + 1} of ${widget.references.length}',
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    ),
  );
}
