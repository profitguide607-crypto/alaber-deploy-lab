import 'dart:typed_data';
import 'dart:ui' as ui;

import 'catalog_image_header.dart';

/// Signature checks alone do not prove an image can be decoded. Bound encoded
/// bytes, dimensions and decoded pixels before allocating a full frame. This is
/// client-side defense only, not storage-provider verification or finalization.
Future<void> verifyCatalogImageContent(Uint8List bytes, String mime) async {
  ui.ImmutableBuffer? buffer;
  ui.ImageDescriptor? descriptor;
  ui.Codec? codec;
  ui.Image? image;
  try {
    final (width, height) = catalogImageDimensions(bytes, mime);
    buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    descriptor = await ui.ImageDescriptor.encoded(buffer);
    codec = await descriptor.instantiateCodec();
    if (codec.frameCount != 1) {
      throw const FormatException('animated_image_not_supported');
    }
    image = (await codec.getNextFrame()).image;
    // JPEG EXIF rotation may swap axes in the platform decoder. Both bounds
    // were checked above; no resize/thumbnail can disguise an oversized source.
    if (!((image.width == width && image.height == height) ||
        (image.width == height && image.height == width))) {
      throw const FormatException('image_decoded_dimensions_mismatch');
    }
  } catch (_) {
    // Never leak signed upload URLs, file paths or native decoder exceptions.
    throw const FormatException('invalid_or_oversized_image_content');
  } finally {
    image?.dispose();
    codec?.dispose();
    descriptor?.dispose();
    buffer?.dispose();
  }
}
