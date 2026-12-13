import 'dart:typed_data';

import 'package:image/image.dart' as image;

import 'catalog_upload_session.dart';

/// Header-only bounds, before a browser/native codec allocates its first frame.
/// ImageDescriptor.width/height are unsupported for encoded images on web.
(int, int) catalogImageDimensions(Uint8List bytes, String mime) {
  validateCatalogImageBytes(bytes, mime);
  const maxPixels = 16777216;
  final image.Decoder decoder = switch (mime) {
    'image/jpeg' => image.JpegDecoder(maxPixels: maxPixels),
    'image/png' => image.PngDecoder(maxPixels: maxPixels),
    'image/webp' => image.WebPDecoder()..maxPixels = maxPixels,
    _ => throw const FormatException('unsupported_image_content'),
  };
  final info = decoder.startDecode(bytes);
  if (info == null ||
      info.width <= 0 ||
      info.height <= 0 ||
      info.width > 8192 ||
      info.height > 8192 ||
      info.width * info.height > maxPixels) {
    throw const FormatException('image_dimensions_exceed_limit');
  }
  if (info.numFrames != 1) {
    throw const FormatException('animated_image_not_supported');
  }
  return (info.width, info.height);
}
