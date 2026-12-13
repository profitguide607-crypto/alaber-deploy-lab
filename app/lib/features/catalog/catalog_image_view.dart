import 'dart:convert';

import 'package:flutter/material.dart';

/// Renders catalog photos stored as bundled assets, offline data URLs, or HTTPS.
/// Unsupported schemes fail closed to a visible placeholder instead of a blank box.
class CatalogImageView extends StatelessWidget {
  const CatalogImageView({
    required this.url,
    required this.fit,
    required this.fallback,
    this.semanticLabel,
    this.cacheWidth = 640,
    this.cacheHeight = 640,
    super.key,
  });

  final String? url;
  final BoxFit fit;
  final Widget fallback;
  final String? semanticLabel;
  final int? cacheWidth;
  final int? cacheHeight;

  @override
  Widget build(BuildContext context) {
    // Render an explicitly stored image reference; never infer a tenant asset.
    var value = url?.trim() ?? '';
    if (value.startsWith('asset:')) value = value.substring(6);
    if (value.startsWith('file:')) value = value.substring(5);
    if (value.startsWith('/')) value = value.substring(1);
    if (value.isEmpty) return fallback;

    final Widget image;
    if (value.startsWith('assets/')) {
      image = Image.asset(
        value,
        fit: fit,
        cacheWidth: cacheWidth,
        cacheHeight: cacheHeight,
        semanticLabel: semanticLabel,
        errorBuilder: (_, _, _) => fallback,
      );
    } else if (value.startsWith('data:image/')) {
      try {
        final match = RegExp(
          r'^data:image/(?:jpeg|png|webp);base64,(.+)$',
          dotAll: true,
        ).firstMatch(value);
        if (match == null) return fallback;
        image = Image.memory(
          base64Decode(match.group(1)!),
          fit: fit,
          cacheWidth: cacheWidth,
          cacheHeight: cacheHeight,
          semanticLabel: semanticLabel,
          errorBuilder: (_, _, _) => fallback,
        );
      } on FormatException {
        return fallback;
      }
    } else if (value.startsWith('https://')) {
      image = Image.network(
        value,
        fit: fit,
        cacheWidth: cacheWidth,
        cacheHeight: cacheHeight,
        semanticLabel: semanticLabel,
        errorBuilder: (_, _, _) => fallback,
      );
    } else {
      return fallback;
    }
    return image;
  }
}
