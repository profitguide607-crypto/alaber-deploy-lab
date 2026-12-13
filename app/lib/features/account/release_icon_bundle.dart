import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';

import '../catalog/catalog_upload_session.dart';
import 'release_icon_png.dart';
import 'desktop_launcher_icons.dart';

/// Creates actual launcher asset paths; never changes the installed application
/// or a bank/company icon. Applying these files belongs to a reviewed release.
Future<Uint8List> buildReleaseIconBundle(String reference) async {
  final match = RegExp(r'^data:(image/(?:png|jpeg|webp));base64,(.+)$')
      .firstMatch(reference);
  if (match == null || reference.length > 5600000) {
    throw const FormatException('Select an icon file from the device');
  }
  final bytes = base64Decode(match[2]!);
  validateCatalogImageBytes(bytes, match[1]!);
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  ui.ImageDescriptor? descriptor;
  try {
    descriptor = await ui.ImageDescriptor.encoded(buffer);
    if (descriptor.width != descriptor.height ||
        descriptor.width < 512 ||
        descriptor.width > 4096) {
      throw const FormatException('Use a square icon from 512 to 4096 pixels');
    }
    final codec = await descriptor.instantiateCodec(
      targetWidth: 1024,
      targetHeight: 1024,
    );
    final frame = await codec.getNextFrame();
    codec.dispose();
    final image = frame.image;
    try {
      final sizes = <String, int>{
        ...desktopReleaseIconSizes,
        for (final e in {
          'mdpi': 48,
          'hdpi': 72,
          'xhdpi': 96,
          'xxhdpi': 144,
          'xxxhdpi': 192,
        }.entries)
          'app/android/app/src/main/res/mipmap-${e.key}/ic_launcher.png':
              e.value,
        'app/web/favicon.png': 32,
        'app/web/icons/Icon-192.png': 192,
        'app/web/icons/Icon-512.png': 512,
        'app/web/icons/Icon-maskable-192.png': 192,
        'app/web/icons/Icon-maskable-512.png': 512,
        for (final e in {
          '20x20@1x': 20,
          '20x20@2x': 40,
          '20x20@3x': 60,
          '29x29@1x': 29,
          '29x29@2x': 58,
          '29x29@3x': 87,
          '40x40@1x': 40,
          '40x40@2x': 80,
          '40x40@3x': 120,
          '60x60@2x': 120,
          '60x60@3x': 180,
          '76x76@1x': 76,
          '76x76@2x': 152,
          '83.5x83.5@2x': 167,
          '1024x1024@1x': 1024,
        }.entries)
          'app/ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-${e.key}.png':
              e.value,
      };
      final archive = Archive(), manifest = <String, dynamic>{};
      for (final entry in sizes.entries) {
        final size = entry.value, recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder);
        canvas.drawColor(const ui.Color(0xffffffff), ui.BlendMode.src);
        final padding = entry.key.contains('maskable') ? size * 0.15 : 0.0;
        canvas.drawImageRect(
          image,
          ui.Rect.fromLTWH(0, 0, 1024, 1024),
          ui.Rect.fromLTWH(
            padding,
            padding,
            size - padding * 2,
            size - padding * 2,
          ),
          ui.Paint()..filterQuality = ui.FilterQuality.high,
        );
        final picture = recorder.endRecording(),
            resized = await picture.toImage(size, size);
        picture.dispose();
        final data = await resized.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        resized.dispose();
        if (data == null) {
          throw const FormatException('Unable to encode launcher icon');
        }
        final png = encodeReleaseIconPng(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          size,
        );
        final encoded = entry.key.endsWith('.ico')
            ? windowsIconFromPng(png)
            : png;
        archive.addFile(ArchiveFile(entry.key, encoded.length, encoded));
        manifest[entry.key] = {
          'pixels': size,
          'bytes': encoded.length,
          'sha256': sha256.convert(encoded).toString(),
        };
      }
      archive.addFile(
        ArchiveFile.string(
          'release-icon-manifest.json',
          jsonEncode({
            'contract': 'alaber_release_icon_assets_v1',
            'source_sha256': sha256.convert(bytes).toString(),
            'requires_reviewed_rebuild': true,
            'desktop_platform_scaffolding_and_runtime_verification_required':
                true,
            'changes_bank_or_company_icons': false,
            'assets': manifest,
          }),
        ),
      );
      return Uint8List.fromList(ZipEncoder().encode(archive));
    } finally {
      image.dispose();
    }
  } finally {
    descriptor?.dispose();
    buffer.dispose();
  }
}
