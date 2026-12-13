import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Opaque RGB PNG, not RGBA with a merely opaque alpha channel (iOS icons).
Uint8List encodeReleaseIconPng(Uint8List rgba, int size) {
  if (rgba.length != size * size * 4) {
    throw const FormatException('Invalid icon pixel buffer');
  }
  final scanlines = Uint8List(size * (size * 3 + 1));
  for (var y = 0; y < size; y++) {
    final row = y * (size * 3 + 1);
    for (var x = 0; x < size; x++) {
      final source = (y * size + x) * 4, target = row + 1 + x * 3;
      if (rgba[source + 3] != 255) {
        throw const FormatException('Launcher icon must be opaque');
      }
      scanlines[target] = rgba[source];
      scanlines[target + 1] = rgba[source + 1];
      scanlines[target + 2] = rgba[source + 2];
    }
  }
  final out = BytesBuilder()..add([137, 80, 78, 71, 13, 10, 26, 10]);
  void chunk(String type, List<int> data) {
    final tag = ascii.encode(type),
        header = ByteData(4)..setUint32(0, data.length);
    final crc = ByteData(4)..setUint32(0, getCrc32([...tag, ...data]));
    out.add(header.buffer.asUint8List());
    out.add(tag);
    out.add(data);
    out.add(crc.buffer.asUint8List());
  }

  final ihdr = ByteData(13)
    ..setUint32(0, size)
    ..setUint32(4, size)
    ..setUint8(8, 8)
    ..setUint8(9, 2);
  chunk('IHDR', ihdr.buffer.asUint8List());
  chunk('IDAT', const ZLibEncoder().encodeBytes(scanlines));
  chunk('IEND', const []);
  return out.takeBytes();
}
