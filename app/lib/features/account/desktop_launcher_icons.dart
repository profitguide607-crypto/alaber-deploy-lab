import 'dart:typed_data';

const desktopReleaseIconSizes = <String, int>{
  forDesktopMac16: 16,
  'app/macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_32.png': 32,
  'app/macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_64.png': 64,
  'app/macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_128.png': 128,
  'app/macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_256.png': 256,
  'app/macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_512.png': 512,
  'app/macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_1024.png': 1024,
  'app/linux/runner/resources/app_icon.png': 256,
  'app/windows/runner/resources/app_icon.ico': 256,
};
const forDesktopMac16 =
    'app/macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_16.png';

/// Windows Vista+ ICO containing an opaque 256px PNG, not a renamed PNG file.
Uint8List windowsIconFromPng(Uint8List png) {
  final header = ByteData(22)
    ..setUint16(2, 1, Endian.little)
    ..setUint16(4, 1, Endian.little)
    ..setUint8(6, 0)
    ..setUint8(7, 0)
    ..setUint16(10, 1, Endian.little)
    ..setUint16(12, 24, Endian.little)
    ..setUint32(14, png.length, Endian.little)
    ..setUint32(18, 22, Endian.little);
  return (BytesBuilder()
        ..add(header.buffer.asUint8List())
        ..add(png))
      .takeBytes();
}
