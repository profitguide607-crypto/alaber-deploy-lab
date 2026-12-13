import 'package:flutter/material.dart';

import 'catalog_models.dart';
import '../catalog_image_view.dart';

/// Amazon-style image album: swipeable hero page + thumbnail rail + counter.
/// Renders the cover first and keeps every photo reachable in one tap.
class ProductAlbumGallery extends StatefulWidget {
  const ProductAlbumGallery({
    super.key,
    required this.images,
    this.height = 320,
    this.onImageTap,
  });

  final List<AlbumImageItem> images;
  final double height;
  final void Function(int index)? onImageTap;

  @override
  State<ProductAlbumGallery> createState() => _ProductAlbumGalleryState();
}

class _ProductAlbumGalleryState extends State<ProductAlbumGallery> {
  final PageController _controller = PageController();
  int _index = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final List<AlbumImageItem> images = widget.images;
    if (images.isEmpty) {
      return Container(
        height: widget.height,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.photo_library_outlined, size: 42, color: theme.colorScheme.outline),
            const SizedBox(height: 8),
            Text('لا توجد صور بعد', style: theme.textTheme.bodyMedium),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Stack(
          children: <Widget>[
            SizedBox(
              height: widget.height,
              child: PageView.builder(
                controller: _controller,
                itemCount: images.length,
                onPageChanged: (int i) => setState(() => _index = i),
                itemBuilder: (BuildContext context, int i) {
                  final AlbumImageItem image = images[i];
                  return GestureDetector(
                    onTap: () => widget.onImageTap?.call(i),
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: CatalogImageView(url: image.storageKey, fit: BoxFit.cover, fallback: const Icon(Icons.image_not_supported_outlined, size: 18)),

                    ),
                  );
                },
              ),
            ),
            Positioned(
              left: 12,
              top: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${_index + 1}/${images.length}',
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
              ),
            ),
            if (images[_index].isPrimary)
              Positioned(
                right: 12,
                top: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'الغلاف',
                    style: TextStyle(color: theme.colorScheme.onPrimary, fontSize: 12),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 64,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: images.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (BuildContext context, int i) {
              final bool selected = i == _index;
              return GestureDetector(
                onTap: () {
                  setState(() => _index = i);
                  _controller.animateToPage(i,
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOut);
                },
                child: Container(
                  width: 64,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: selected ? theme.colorScheme.primary : theme.dividerColor,
                      width: selected ? 2 : 1,
                    ),
                    color: theme.colorScheme.surfaceContainerHighest,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: CatalogImageView(url: images[i].storageKey, fit: BoxFit.cover, fallback: const Icon(Icons.image_not_supported_outlined, size: 18)),

                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
